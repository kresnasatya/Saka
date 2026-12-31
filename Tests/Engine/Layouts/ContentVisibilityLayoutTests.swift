import Testing

@testable import Engine
@testable import TestSupport

// CSS Containment 2 §4
@Suite(.serialized)
@MainActor
struct ContentVisibilityLayoutTests {
    private static let rules: String = """
        html { width: 600px; } html, body, div, p { display: block; margin: 0; padding: 0; } .h { content-visibility: hidden; }
        """

    // MARK: - What is left out

    @Test(arguments: ["block", "flex", "grid", "inline-block", "inline-flex", "list-item", "flow-root", "table-caption"])
    func theContentsMakeNoBoxes(display: String) throws {
        let page: LayoutTestPage = page("<div id=x class=h style='display: \(display); padding: 3px'>one<p>two</p><b>three</b></div>after")
        #expect(texts(page) == ["after"])
        let box: Rect = try rect("x", page)
        #expect(box.bottom - box.top == 6)
    }

    // CSS Containment 2 §3.1: size containment has no effect on these, so their contents stay.
    @Test(arguments: ["inline", "table", "inline-table"])
    func otherBoxesKeepTheirContents(display: String) {
        #expect(texts(page("<div id=x class=h style='display: \(display)'>one</div>")) == ["one"])
    }

    @Test func theCellsOfATableKeepTheirContents() {
        #expect(texts(page("<div style='display: table'><div style='display: table-row'><div class=h style='display: table-cell'>one</div></div></div>")) == ["one"])
    }

    @Test func theBoxKeepsItsOwnLook() throws {
        let page: LayoutTestPage = page("<div id=x class=h style='width: 100px; height: 40px; background-color: red'>one<div style='height: 500px'></div></div><div id=y>two</div>")
        let box: Rect = try rect("x", page)
        #expect(box.right - box.left == 100 && box.bottom - box.top == 40)
        #expect(try rect("y", page).top == box.bottom)
        page.frame.paint()
        #expect(page.frame.displayList.contains(where: { if case .rect(_, let color) = $0 { return color == BrowserColor(cssName: "red") } else { return false } }))
    }

    // CSS Containment 2 §3.5: paint containment cuts off a marker outside of the box.
    @Test(arguments: [("", true), ("content-visibility: hidden", false)])
    func anItemShowsNoMarker(style: String, isShown: Bool) {
        let page: LayoutTestPage = page("<div style='padding-left: 40px'><div style='display: list-item; list-style-type: decimal; \(style)'>one</div></div>")
        page.frame.paint()
        #expect(page.frame.displayList.contains(where: { if case .text(let text, _, _, _) = $0 { return text == "1." } else { return false } }) == isShown)
    }

    // CSS Containment 2 §3.3: layout containment makes a formatting context of its own.
    @Test func theBoxStandsBesideAFloat() throws {
        let page: LayoutTestPage = page("<div id=f style='float: left; width: 50px; height: 50px'></div><div id=x class=h style='height: 20px'>one</div>")
        #expect(try rect("x", page).left == rect("f", page).right)
    }

    // MARK: - Replaced elements

    @Test func aCanvasHasNoNaturalSizeAndIsNotDrawn() throws {
        let page: LayoutTestPage = page("<canvas id=x class=h width=70 height=30></canvas><canvas id=y width=70 height=30></canvas>")
        let hidden: Rect = try rect("x", page), shown: Rect = try rect("y", page)
        #expect(hidden.right - hidden.left == 0 && shown.right - shown.left == 70)
    }

    @Test func anImageIsNotDrawn() throws {
        for (style, count): (String, Int) in [("", 1), ("content-visibility: hidden", 0)] {
            let page: LayoutTestPage = page("<img id=x style='width: 20px; height: 20px; \(style)'>")
            let image: any BrowserImage = try #require(PlatformServices.backend.makeImage(pixels: [0xFF00_00FF], width: 1, height: 1))
            let element: ElementRef = try #require(page.firstElement(id: "x"))
            element.dom.setPageImage(PageImage(image: image, isReadable: true), of: element.id)
            page.frame.setNeedsRender()
            page.frame.render()
            page.frame.paint()
            #expect(page.frame.displayList.filter({ if case .clippedImage = $0 { return true } else { return false } }).count == count)
            let box: Rect = try rect("x", page)
            #expect(box.right - box.left == 20)
        }
    }

    // MARK: - Changes

    @Test(arguments: ["<div id=x>one<p>two</p></div><p>end</p>", "<div id=x>one <b>two</b></div><p>end</p>", "<p>a <span id=x style='display: inline-block'>one <b>two</b></span> b</p>", "<div id=x style='display: flex'><p>one</p><p>two</p></div>", "a <canvas id=x width=70 height=30></canvas> b"])
    func itCanBeSwitched(html: String) throws {
        let page: LayoutTestPage = page(html)
        let before: [String] = texts(page)
        for value: String in ["hidden", "visible", "hidden"] {
            setInlineStyle(try #require(page.firstElement(id: "x")), property: "content-visibility", value: value)
            page.frame.setNeedsStyleSubtree(try #require(page.firstElement(id: "x")).ref)
            page.frame.render()
            #expect(texts(page) == (value == "hidden" ? before.filter({ !["one", "two"].contains($0) }) : before))
            expectIncrementalMatchesFull(page)
        }
    }

    @Test func whatAScriptAddsStaysHidden() throws {
        let page: LayoutTestPage = page("<div id=x class=h><p id=p>one</p></div>")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        for code: String in ["x.appendChild(document.createElement('p')).textContent = 'new'", "x.insertBefore(document.createElement('p'), p).textContent = 'new'", "p.textContent = 'changed'", "x.append('text')"] {
            page.frame.js.run(script: "test", code: "var x = document.getElementById('x'), p = document.getElementById('p'); \(code)")
            page.frame.render()
            #expect(texts(page).isEmpty)
            expectIncrementalMatchesFull(page)
        }
        page.frame.js.run(script: "test", code: "x.className = ''")
        page.frame.render()
        #expect(texts(page) == ["new", "changed", "new", "text"])
        expectIncrementalMatchesFull(page)
    }

    @Test func thePageItselfCanBeHidden() {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body>one</body></html>", rules: Self.rules + "html { content-visibility: hidden; }")
        #expect(texts(page).isEmpty)
    }

    // MARK: - Hit testing

    @Test func theBoxIsHitInsteadOfItsContents() {
        let page: LayoutTestPage = page("<div id=x class=h style='height: 50px'><p id=p style='height: 50px'>one</p></div>")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        #expect(page.frame.js.evaluate("var r = document.getElementById('x').getBoundingClientRect(); document.elementFromPoint(r.left + 5, r.top + 5).id") == "x")
    }

    private func page(_ html: String) -> LayoutTestPage {
        return LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: Self.rules)
    }

    private func texts(_ page: LayoutTestPage) -> [String] {
        let tree: LayoutTree = page.tree
        return treeToList(tree, tree.rootID).filter({ tree.isText($0) }).map({ tree.textString($0) })
    }

    private func rect(_ id: String, _ page: LayoutTestPage) throws -> Rect {
        let element: ElementRef = try #require(page.firstElement(id: id))
        return try #require(page.frame.boundingRect(of: element.id))
    }
}
