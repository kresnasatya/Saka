import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridUpdateTests {
    private func makePage() -> GridPage {
        let page: GridPage = GridPage(
            "<p id=\"a\">one</p><p id=\"b\">two two</p><div id=\"c\"><p id=\"in\">three</p></div><p id=\"d\">four</p><div id=\"e\"><p id=\"e1\">x</p><p id=\"e2\">y</p></div><p id=\"f\">last</p>",
            css: "#e { display: grid; grid-template-columns: auto auto; } #d { padding: 3px; } .wide { width: 200px; }",
            box: "grid-template-columns: auto auto 1fr; gap: 4px;"
        )
        page.enableScripts()
        return page
    }

    private func expectSettled(_ page: GridPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page.page, sourceLocation: sourceLocation)
    }

    @Test(arguments: [
        "$('grid').append(document.createElement('p'))", "var p = document.createElement('p'); p.textContent = 'new words here'; $('grid').insertBefore(p, $('b'))", "$('b').remove()", "$('a').remove(); $('b').remove(); $('c').remove()",
        "$('grid').append($('a'))", "$('grid').insertBefore($('f'), $('a'))", "$('grid').append('loose text')", "$('grid').insertBefore(document.createTextNode('loose'), $('c'))", "$('grid').textContent = 'only text'", "$('grid').textContent = ''",
        "$('a').textContent = 'one much wider than it was'", "$('f').textContent = 'a wide last item moves the first column'", "$('in').textContent = 'deep down'", "$('e2').textContent = 'inside the inner grid'", "$('in').append(document.createElement('p'))",
        "$('b').style.width = '120px'", "$('b').style.height = '90px'", "$('in').style.paddingLeft = '30px'", "$('in').style.marginRight = '30px'", "$('d').style.margin = '11px'", "$('d').style.fontSize = '30px'", "$('a').className = 'wide'",
        "$('grid').style.gridTemplateColumns = '50px 1fr'", "$('grid').style.gridTemplateColumns = 'none'", "$('grid').style.gap = '20px 1px'", "$('grid').style.width = '500px'", "$('grid').style.height = '400px'", "$('grid').style.direction = 'rtl'", "$('grid').style.zoom = 2",
        "$('b').style.gridColumn = 'span 2'", "$('b').style.gridArea = '1 / 1'", "$('b').style.gridColumn = '5'", "$('f').style.gridRow = '-3'", "$('d').style.overflow = 'hidden'", "$('c').style.display = 'none'", "$('c').style.position = 'absolute'", "$('c').style.position = 'fixed'",
        "$('grid').style.display = 'block'", "$('grid').style.display = 'none'", "$('e').style.display = 'block'", "$('c').style.display = 'grid'", "$('e').style.width = '10px'", "$('e').style.gridTemplateColumns = '99px 1fr 1fr'", "$('grid').style.position = 'relative'",
    ])
    func aChangeGivesTheSameAsANewLayout(code: String) {
        let page: GridPage = makePage()
        page.run(code)
        expectSettled(page)
        let untouched: String = renderSignature(page.page.frame)
        page.run("document.body.append(document.createElement('p'))")
        expectSettled(page)
        page.run("document.body.lastChild.remove()")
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
        page.run("$('f').textContent = 'other'")
        #expect(profiler.snapshot()["layout.grid.measured"]?.count == 1)
    }
}
