import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexUpdateTests {
    private func makePage(_ box: String = "") -> GridPage {
        let page: GridPage = GridPage(
            "<p id=\"a\">one</p><p id=\"b\">two two</p><div id=\"c\"><p id=\"in\">three</p></div>loose<input id=\"q\"><div id=\"e\"><p id=\"e1\">x</p><p id=\"e2\">y</p></div><p id=\"f\">last</p>",
            css: "#e { display: flex; } #b { flex: 1; } #q { width: 40px; } .wide { width: 200px; }",
            box: "display: flex; gap: 4px; \(box)"
        )
        page.enableScripts()
        return page
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    @Test(arguments: [
        "$('grid').append(document.createElement('p'))", "var p = document.createElement('p'); p.textContent = 'new words here'; $('grid').insertBefore(p, $('b'))", "$('b').remove()", "$('grid').append($('a'))", "$('grid').append('loose text')", "$('grid').insertBefore(document.createTextNode('loose'), $('c'))", "$('grid').textContent = 'only text'", "$('grid').textContent = ''",
        "$('a').textContent = 'one much wider than it was'", "$('in').textContent = 'deep down'", "$('e2').textContent = 'inside the inner row'", "$('in').append(document.createElement('p'))", "$('a').className = 'wide'", "$('b').style.flex = 'none'", "$('a').style.flexGrow = 2", "$('b').style.flexBasis = '90%'", "$('f').style.flexShrink = 0; $('f').style.width = '500px'",
        "$('c').style.overflow = 'hidden'", "$('c').style.minWidth = 0", "$('a').style.maxWidth = '3px'", "$('q').style.flex = 1", "$('q').style.width = '90px'", "$('q').style.minWidth = '50%'", "$('grid').style.gap = '20px'", "$('grid').style.width = '90px'", "$('grid').style.height = '400px'", "$('grid').style.direction = 'rtl'", "$('grid').style.zoom = 2", "$('d')",
        "$('grid').style.flexDirection = 'column'", "$('grid').style.flexWrap = 'wrap'", "$('grid').style.display = 'grid'", "$('grid').style.display = 'block'", "$('e').style.display = 'block'", "$('e').style.flexDirection = 'column'", "$('c').style.display = 'none'", "$('c').style.position = 'absolute'", "$('c').style.position = 'fixed'", "$('b').style.fontSize = '30px'",
    ])
    func aChangeGivesTheSameAsANewLayout(code: String) {
        for box: String in ["", "flex-direction: column", "flex-direction: column; height: 300px", "flex-flow: row-reverse wrap-reverse; width: 120px; height: 200px", "flex-flow: column wrap; height: 70px"] {
            let page: GridPage = makePage(box)
            page.run(code)
            expectSettled(page)
            let untouched: String = renderSignature(page.page.frame)
            page.run("document.body.append(document.createElement('p'))")
            expectSettled(page)
            page.run("document.body.lastChild.remove()")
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

    @Test(arguments: ["flex-direction: row", "flex-direction: column", "flex-direction: column; height: 300px", "flex-flow: wrap; width: 130px", "flex-flow: column wrap; height: 90px"])
    func manyRandomChanges(box: String) {
        let page: GridPage = makePage(box)
        var seed: UInt64 = 5
        func random(_ count: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(count))
        }
        let ids: [String] = ["a", "b", "c", "e", "f", "in", "q", "e1", "e2", "grid"]
        let changes: [(String, [String])] = [
            ("width", ["auto", "40px", "150px", "50%"]), ("height", ["auto", "10px", "70px", "50%"]), ("min-height", ["auto", "0", "30px"]), ("max-height", ["none", "40px"]), ("display", ["block", "flex", "flex", "grid", "none"]), ("flex", ["1", "none", "0 1 auto", "2 3 30px", "1 1 0px"]), ("flex-flow", ["row", "column", "row wrap", "row-reverse wrap-reverse", "column wrap", "column-reverse wrap-reverse"]), ("order", ["0", "1", "-1"]), ("align-content", ["normal", "center", "end"]), ("min-width", ["auto", "0", "60px"]), ("max-width", ["none", "50px"]),
            ("gap", ["0", "7px"]), ("padding-left", ["0", "9px"]), ("margin", ["0", "9px"]), ("justify-content", ["normal", "center", "space-between"]), ("align-items", ["normal", "center", "end"]), ("align-self", ["auto", "stretch", "center"]), ("margin", ["auto", "0 auto", "0"]), ("font-size", ["10px", "25px"]), ("overflow", ["visible", "hidden"]),
        ]
        for _ in 0..<200 {
            let change: (String, [String]) = changes[random(changes.count)]
            page.setStyle(ids[random(ids.count)], change.0, change.1[random(change.1.count)])
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page.page, within: 0.000_001)
        }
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
        page.run("$('f').textContent = 'other'")
        #expect(profiler.snapshot()["layout.flex.measured"]?.count == 1)
    }
}
