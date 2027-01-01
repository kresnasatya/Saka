import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexUpdateTests {
    private func makePage(_ box: String = "") -> GridPage {
        return GridPage.flexBoxes(box)
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    @Test(arguments: [
        [.add("p", into: "grid")], [.add("p", ["id": "new"], into: "grid", before: "b"), .text("new words here", in: "new")], [.remove("b")], [.move("a", into: "grid")], [.addText("loose text", into: "grid")], [.addText("loose", into: "grid", before: "c")], [.text("only text", in: "grid")], [.empty("grid")],
        [.text("one much wider than it was", in: "a")], [.text("deep down", in: "in")], [.text("inside the inner row", in: "e2")], [.add("p", into: "in")], [.className("wide", of: "a")], [.style("flex", of: "b", to: "none")], [.style("flex-grow", of: "a", to: "2")], [.style("flex-basis", of: "b", to: "90%")],
        [.style("flex-shrink", of: "f", to: "0"), .style("width", of: "f", to: "500px")], [.style("overflow", of: "c", to: "hidden")], [.style("min-width", of: "c", to: "0")], [.style("max-width", of: "a", to: "3px")], [.style("flex", of: "q", to: "1")], [.style("width", of: "q", to: "90px")], [.style("min-width", of: "q", to: "50%")],
        [.style("gap", of: "grid", to: "20px")], [.style("width", of: "grid", to: "90px")], [.style("height", of: "grid", to: "400px")], [.style("direction", of: "grid", to: "rtl")], [.style("zoom", of: "grid", to: "2")], [],
        [.style("flex-direction", of: "grid", to: "column")], [.style("flex-wrap", of: "grid", to: "wrap")], [.style("display", of: "grid", to: "grid")], [.style("display", of: "grid", to: "block")], [.style("display", of: "e", to: "block")], [.style("flex-direction", of: "e", to: "column")],
        [.style("display", of: "c", to: "none")], [.style("position", of: "c", to: "absolute")], [.style("position", of: "c", to: "fixed")], [.style("font-size", of: "b", to: "30px")],
    ] as [[PageEdit]])
    func aChangeGivesTheSameAsANewLayout(edits: [PageEdit]) {
        for box: String in ["", "flex-direction: column", "flex-direction: column; height: 300px", "flex-flow: row-reverse wrap-reverse; width: 120px; height: 200px", "flex-flow: column wrap; height: 70px"] {
            let page: GridPage = makePage(box)
            page.apply(edits)
            expectSettled(page)
            let untouched: String = renderSignature(page.page.frame)
            page.apply([.add("p", into: "body")])
            expectSettled(page)
            page.apply([.remove("body/last")])
            #expect(renderSignature(page.page.frame) == untouched)
        }
    }

    @Test(arguments: [
        ("grid", "display", ["block", "flex", "grid", "none", "flex"]), ("grid", "flex-direction", ["column", "column-reverse", "row-reverse", "row"]), ("grid", "flex-wrap", ["wrap", "wrap-reverse", "nowrap"]), ("grid", "align-content", ["center", "end", "normal"]), ("b", "order", ["1", "-1", "0"]), ("c", "position", ["absolute", "static", "fixed", "static"]), ("c", "display", ["none", "flex", "grid", "block"]), ("q", "flex", ["1", "none", "2 2 10px"]), ("b", "flex", ["none", "1"]),
        ("grid", "width", ["90px", "700px"]), ("a", "font-size", ["40px", "10px"]), ("e", "flex-direction", ["column", "row"]), ("b", "margin-bottom", ["30px", "0"]), ("b", "margin-top", ["30px", "auto", "0"]), ("a", "height", ["50%", "400px", "auto"]), ("grid", "height", ["80px", "auto", "500px"]), ("grid", "row-gap", ["10%", "0"]), ("q", "min-height", ["60px", "0"]),
    ])
    func aChangeCanBeTakenBack(id: String, property: String, values: [String]) {
        for box: String in ["", "flex-direction: column; height: 300px", "flex-flow: wrap; width: 120px", "flex-flow: column wrap-reverse; height: 70px"] {
            let page: GridPage = makePage(box)
            for value: String in values {
                page.setStyle(id, property, value)
                expectSettled(page)
            }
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

    @Test(arguments: RandomLayoutPage.flexBoxStyles)
    func aFewRandomChanges(box: String) throws {
        try RandomLayoutPage.flexBoxes(box).change(times: 10, seed: 5)
    }

    @Test(arguments: ["flex", "grid"])
    func aChangeWhileTheBoxWasABlockIsMeasured(display: String) {
        let page: GridPage = makePage()
        page.setStyle("grid", "display", display)
        page.setStyle("b", "white-space", "nowrap")
        page.setStyle("grid", "display", "block")
        page.setStyle("b", "white-space", "normal")
        page.setStyle("grid", "width", "60px")
        page.setStyle("grid", "display", display)
        expectSettled(page)
    }

    @Test func aStillRowIsNotMeasuredAgain() {
        let page: GridPage = makePage()
        page.apply([.text("other", in: "f")])
        #expect(profiler.snapshot()["layout.flex.measured"]?.count == 1)
    }
}
