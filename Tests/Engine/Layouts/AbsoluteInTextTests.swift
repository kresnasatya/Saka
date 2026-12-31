import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AbsoluteInTextTests {
    private static let rules: String = """
        html { width: 600px; }
        html, body, div, p { display: block; margin: 0; padding: 0; }
        .abs { position: absolute; }
        """

    private func page(_ html: String, _ rules: String = "") -> LayoutTestPage {
        return LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: Self.rules + rules)
    }

    private func rect(_ page: LayoutTestPage, _ id: String) throws -> Rect {
        return page.tree.selfRect(try #require(page.firstElement(id: id)?.ref.layoutID))
    }

    private func lineCount(_ page: LayoutTestPage, _ id: String) throws -> Int {
        return page.lineIDs(in: try #require(page.firstElement(id: id))).filter({ !page.tree.childrenIDs(of: $0).isEmpty }).count
    }

    private func height(_ page: LayoutTestPage, _ id: String) throws -> CGFloat {
        let found: Rect = try rect(page, id)
        return found.bottom - found.top
    }

    // MARK: - The text around it

    // CSS 2.1 §9.6: the box has no impact on what comes after it.
    @Test(arguments: [
        #"one <span id="x" class="abs">note</span> two"#, #"<span id="x" class="abs">note</span> one two"#, #"one two <span id="x" class="abs">note</span>"#,
        #"one <b><span id="x" class="abs">note</span></b> two"#, #"one <b>two <i id="x" class="abs">note</i></b>"#, #"one <div id="x" class="abs">note</div> two"#,
        #"one <b>two <div id="x" class="abs">note</div></b>"#, #"one <input id="x" class="abs"> two"#,
    ])
    func theTextIsPlacedAsIfItWereNotThere(html: String) throws {
        let found: LayoutTestPage = page(#"<div id="p">\#(html)</div><p id="next">next</p>"#)
        let plain: LayoutTestPage = page(#"<div id="p">one two</div><p id="next">next</p>"#)
        #expect(try height(found, "p") == height(plain, "p"))
        #expect(try rect(found, "next").top == rect(plain, "next").top)
        for word: String in ["one", "two"] {
            #expect(found.textPoint(word, offset: 0) == plain.textPoint(word, offset: 0), "\(word)")
        }
        expectIncrementalMatchesFull(found)
    }

    @Test(arguments: [
        #"<p>a</p> <span class="abs">note</span> <p id="last">b</p>"#, #"<p>a</p> <div class="abs">note</div> <p id="last">b</p>"#, #"<p>a</p><div class="abs">note</div><p id="last">b</p>"#,
    ])
    func spacesAroundItMakeNoLine(html: String) throws {
        let found: LayoutTestPage = page(#"<div id="box">\#(html)</div>"#)
        let plain: LayoutTestPage = page(#"<div id="box"><p>a</p><p id="last">b</p></div>"#)
        #expect(try rect(found, "last").top == rect(plain, "last").top)
        #expect(try height(found, "box") == height(plain, "box"))
    }

    @Test(arguments: [#"<span class="abs">a</span>"#, #" <span class="abs">a</span> <b class="abs">b</b> "#, #"<div class="abs">a</div> <div class="abs">b</div>"#])
    func aBlockWithNothingElseHasNoHeight(html: String) throws {
        #expect(try height(page(#"<div id="box">\#(html)</div>"#), "box") == 0)
    }

    @Test func itDoesNotWidenAFloat() throws {
        let found: LayoutTestPage = page(#"<div id="f">one <b><span class="abs">a very long note</span></b></div>"#, "#f { float: left; }")
        let plain: LayoutTestPage = page(#"<div id="f">one <b></b></div>"#, "#f { float: left; }")
        #expect(try rect(found, "f") == rect(plain, "f"))
    }

    // MARK: - The box itself

    // CSS 2.1 §10.3.7 and §10.6.4: without edges the box stays where it would have been.
    @Test func anInlineBoxStaysAtItsPlaceInTheLine() throws {
        let found: LayoutTestPage = page(#"<p>above</p><p id="p">one <span id="x">note</span> two</p>"#, "#x { position: absolute; }")
        let still: LayoutTestPage = page(#"<p>above</p><p id="p">one <span id="x">note</span> two</p>"#)
        #expect(found.textPoint("note", offset: 0) == still.textPoint("note", offset: 0))
        let box: Rect = try rect(found, "x")
        #expect(box.right - box.left < 100)
    }

    @Test func aBlockGoesBelowTheTextBeforeIt() throws {
        let found: LayoutTestPage = page(#"<div id="box">one <div id="x" class="abs">menu</div></div>"#)
        let x: Rect = try rect(found, "x")
        let box: Rect = try rect(found, "box")
        #expect(x.top == box.bottom)
        #expect(x.left == box.left)
    }

    @Test func itIsHitWhereItShows() throws {
        let found: LayoutTestPage = page(#"<p id="p">one <span id="x" class="abs">note</span></p>"#)
        let note: Point = found.textPoint("note", offset: 1)
        let hit: LayoutHit = try #require(found.laidOut.hitTest(found.tree.rootID, x: note.x, y: note.y))
        #expect(found.tree.inputs.parent(hit.dom) == found.firstElement(id: "x")?.id)
    }

    // MARK: - Changes

    @Test(arguments: [
        #"one <span id="x">note</span> two"#, #"<p>a</p>one <span id="x">note</span> two<p>b</p>"#, #"<p>a</p><span id="x">note</span><p>b</p>"#, #"one <b>two <span id="x">note</span></b> three"#,
        #"<p>a</p><div id="x">note</div> one"#,
    ])
    func positionCanBeSwitched(html: String) throws {
        let page: LayoutTestPage = page(#"<div id="box">\#(html)</div><p>after</p>"#)
        let x: ElementRef = try #require(page.firstElement(id: "x"))
        for (name, value): (String, String) in [
            ("position", "absolute"), ("font-size", "30px"), ("position", "static"), ("position", "absolute"), ("display", "none"), ("display", "inline"), ("display", "block"), ("float", "left"),
            ("position", "static"), ("position", "absolute"), ("float", "none"), ("position", "static"),
        ] {
            setInlineStyle(x, property: name, value: value)
            page.frame.setNeedsStyle(x.ref)
            page.frame.render()
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page)
        }
    }

    @Test(arguments: [
        "box.append(note(), ' three')", "box.append('three ', note())", "box.append(document.createElement('p'), note(), 'four')", "box.insertBefore(note(), last)", "box.insertBefore(document.createTextNode('new '), x)",
        "x.textContent = 'a longer note'", "x.remove()", "last.remove(); box.append(note())", "box.firstChild.remove()", "box.prepend(note())", "box.insertBefore(document.createElement('p'), x)",
    ])
    func childrenComeAndGo(code: String) {
        for html: String in [
            #"one <span id="x" class="abs">note</span> two <b id="last">end</b>"#, #"<p>a</p>one <span id="x" class="abs">note</span> two<p id="last">b</p>"#, #"<p>a</p><div id="x" class="abs">note</div><p id="last">b</p>"#,
            #"<p>a</p><p id="last">b</p>text <div id="x" class="abs">note</div>"#,
        ] {
            let page: LayoutTestPage = page(#"<div id="box">\#(html)</div><p>after</p>"#)
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.run(script: "test", code: """
                var box = document.getElementById('box'), x = document.getElementById('x'), last = document.getElementById('last');
                function note() { var made = document.createElement('span'); made.className = 'abs'; made.textContent = 'made'; return made; }
                \(code)
                """)
            page.frame.render()
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page)
        }
    }
}
