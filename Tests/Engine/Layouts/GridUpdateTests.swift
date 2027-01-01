import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridUpdateTests {
    private func makePage() -> GridPage {
        return GridPage(
            "<p id=\"a\">one</p><p id=\"b\">two two</p><div id=\"c\"><p id=\"in\">three</p></div><p id=\"d\">four</p><div id=\"e\"><p id=\"e1\">x</p><p id=\"e2\">y</p></div><p id=\"f\">last</p>",
            css: "#e { display: grid; grid-template-columns: auto auto; } #d { padding: 3px; } .wide { width: 200px; }",
            box: "grid-template-columns: auto auto 1fr; gap: 4px;"
        )
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    @Test(arguments: [
        [.add("p", into: "grid")], [.add("p", ["id": "new"], into: "grid", before: "b"), .text("new words here", in: "new")], [.remove("b")], [.remove("a"), .remove("b"), .remove("c")],
        [.move("a", into: "grid")], [.move("f", into: "grid", before: "a")], [.addText("loose text", into: "grid")], [.addText("loose", into: "grid", before: "c")], [.text("only text", in: "grid")], [.empty("grid")],
        [.text("one much wider than it was", in: "a")], [.text("a wide last item moves the first column", in: "f")], [.text("deep down", in: "in")], [.text("inside the inner grid", in: "e2")], [.add("p", into: "in")],
        [.style("width", of: "b", to: "120px")], [.style("height", of: "b", to: "90px")], [.style("padding-left", of: "in", to: "30px")], [.style("margin-right", of: "in", to: "30px")], [.style("margin", of: "d", to: "11px")], [.style("font-size", of: "d", to: "30px")], [.className("wide", of: "a")],
        [.style("grid-template-columns", of: "grid", to: "50px 1fr")], [.style("grid-template-columns", of: "grid", to: "none")], [.style("gap", of: "grid", to: "20px 1px")], [.style("width", of: "grid", to: "500px")], [.style("height", of: "grid", to: "400px")], [.style("direction", of: "grid", to: "rtl")], [.style("zoom", of: "grid", to: "2")],
        [.style("grid-column", of: "b", to: "span 2")], [.style("grid-area", of: "b", to: "1 / 1")], [.style("grid-column", of: "b", to: "5")], [.style("grid-row", of: "f", to: "-3")], [.style("overflow", of: "d", to: "hidden")], [.style("display", of: "c", to: "none")], [.style("position", of: "c", to: "absolute")], [.style("position", of: "c", to: "fixed")],
        [.style("display", of: "grid", to: "block")], [.style("display", of: "grid", to: "none")], [.style("display", of: "e", to: "block")], [.style("display", of: "c", to: "grid")], [.style("width", of: "e", to: "10px")], [.style("grid-template-columns", of: "e", to: "99px 1fr 1fr")], [.style("position", of: "grid", to: "relative")],
    ] as [[PageEdit]])
    func aChangeGivesTheSameAsANewLayout(edits: [PageEdit]) {
        let page: GridPage = makePage()
        page.apply(edits)
        expectSettled(page)
        let untouched: String = renderSignature(page.page.frame)
        page.apply([.add("p", into: "body")])
        expectSettled(page)
        page.apply([.remove("body/last")])
        #expect(renderSignature(page.page.frame) == untouched)
    }

    @Test(arguments: [
        ("grid", "display", ["block", "grid", "none", "grid"]), ("c", "position", ["absolute", "static", "fixed", "static"]), ("b", "grid-column", ["3", "span 3", "auto"]), ("c", "display", ["none", "grid", "block"]), ("b", "height", ["100px", "auto", "5px"]),
        ("grid", "height", ["300px", "auto"]), ("d", "width", ["150px", "auto"]), ("a", "font-size", ["40px", "10px"]), ("grid", "justify-content", ["center", "stretch", "end", "normal"]), ("b", "order", ["1", "-1", "0"]),
    ])
    func aChangeCanBeTakenBack(id: String, property: String, values: [String]) {
        let page: GridPage = makePage()
        for value: String in values {
            page.setStyle(id, property, value)
            expectSettled(page)
        }
    }

    @Test func theWindowGetsNarrowerAndWider() {
        let page: GridPage = makePage()
        page.setStyle("grid", "width", "auto")
        for width: CGFloat in [300, 90, 1000] {
            page.page.frame.setViewport(width: width, height: 600)
            page.page.frame.setNeedsViewportResize()
            page.page.frame.render()
            expectSettled(page)
        }
    }

    @Test func manyRandomChanges() {
        let page: GridPage = makePage()
        var seed: UInt64 = 42
        func random(_ count: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(count))
        }
        let ids: [String] = ["a", "b", "c", "d", "e", "f", "in", "e1", "e2", "grid"]
        let changes: [(String, [String])] = [
            ("width", ["auto", "40px", "150px"]), ("height", ["auto", "10px", "70px"]), ("display", ["block", "grid", "none"]), ("position", ["static", "absolute"]), ("grid-column", ["auto", "2", "span 2", "1 / 3"]), ("grid-row", ["auto", "1", "span 2"]),
            ("grid-template-columns", ["none", "1fr 1fr", "auto 20px", "max-content auto"]), ("gap", ["0", "7px"]), ("padding-left", ["0", "9px"]), ("margin-top", ["0", "9px"]), ("font-size", ["10px", "25px"]), ("float", ["none", "left"]), ("justify-content", ["normal", "center", "space-between"]), ("align-content", ["normal", "end", "space-around"]), ("order", ["0", "1", "-1"]), ("min-height", ["auto", "90px"]),
        ]
        for _ in 0..<150 {
            let change: (String, [String]) = changes[random(changes.count)]
            page.setStyle(ids[random(ids.count)], change.0, change.1[random(change.1.count)])
            expectSettled(page)
        }
    }

    @Test func aStillGridIsNotMeasuredAgain() {
        let page: GridPage = makePage()
        page.apply([.text("other", in: "f")])
        #expect(profiler.snapshot()["layout.grid.measured"]?.count == 1)
    }
}
