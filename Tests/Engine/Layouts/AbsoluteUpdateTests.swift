import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AbsoluteUpdateTests {
    private func makePage() -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage.absoluteBoxes()
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }

    private func set(_ page: LayoutTestPage, _ id: String, _ property: String, _ value: String) throws {
        let element: ElementRef = try #require(page.firstElement(id: id))
        setInlineStyle(element, property: property, value: value)
        page.frame.setNeedsStyle(element.ref)
        page.frame.render()
    }

    private func expectSettled(_ page: LayoutTestPage, sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page, sourceLocation: sourceLocation)
    }

    private func rect(_ page: LayoutTestPage, _ id: String) throws -> Rect {
        return page.tree.selfRect(try #require(page.firstElement(id: id)?.ref.layoutID))
    }

    @Test(arguments: [
        ("a", "position", ["static", "absolute", "relative"]), ("b", "position", ["relative", "static", "sticky"]), ("c", "position", ["relative", "static"]), ("d", "position", ["relative", "static"]), ("y", "position", ["static", "relative", "absolute"]),
        ("x", "position", ["static", "absolute"]), ("a", "width", ["250px", "auto"]), ("a", "height", ["300px", "auto"]), ("a", "padding", ["20px", "0"]), ("a", "border", ["6px solid red", "0"]), ("a", "margin-left", ["40px", "0"]),
        ("intro", "font-size", ["50px", "16px"]), ("before", "height", ["90px", "auto"]), ("b", "margin-top", ["33px", "0"]), ("b", "display", ["none", "block", "grid"]), ("d", "display", ["block", "inline", "none"]), ("a", "zoom", ["2", "1"]),
        ("x", "right", ["auto", "20px"]), ("x", "left", ["10%", "auto"]), ("x", "width", ["80px", "auto"]), ("y", "top", ["auto", "10px"]), ("y", "display", ["none", "block"]), ("g", "position", ["relative", "static"]), ("g", "display", ["block", "grid"]), ("w", "position", ["static", "absolute"]),
        ("a", "overflow", ["scroll", "visible"]), ("a", "float", ["right", "none"]),
        ("x", "bottom", ["0", "10%", "auto"]), ("y", "bottom", ["5px", "auto"]), ("y", "height", ["50%", "100%", "auto"]), ("w", "height", ["100%", "9px"]), ("b", "transform", ["translate(5px, 5px)", "none"]), ("a", "transform", ["translate(5px, 5px)", "translate(9px, 9px)", "none"]),
    ])
    func aChangeCanBeTakenBack(id: String, property: String, values: [String]) throws {
        let page: LayoutTestPage = makePage()
        expectSettled(page)
        for value: String in values {
            try set(page, id, property, value)
            expectSettled(page)
        }
    }

    @Test(arguments: [
        "$('x').textContent = 'a much longer badge'", "$('d').firstChild.data = 'longer bold text '", "$('b').remove()", "$('c').prepend('new text ')", "$('a').append($('y'))", "$('b').append($('x'))", "document.body.append($('y'))",
        "$('z').remove()", "$('y').innerHTML = '<div class=n>new</div>'", "$('e').remove(); $('c').append(document.createElement('p'))", "var n = document.createElement('div'); n.style = 'position: absolute; right: 1px; top: 25%'; n.textContent = 'n'; $('b').append(n)",
        "$('g').prepend($('x'))", "$('a').innerHTML = '<span style=\"position: absolute; left: 3px\">only</span>'", "$('intro').remove()",
    ])
    func scriptsMoveThings(code: String) {
        let page: LayoutTestPage = makePage()
        page.frame.js.run(script: "change", code: "function $(id) { return document.getElementById(id); } \(code)")
        page.frame.render()
        expectSettled(page)
    }

    @Test func aBoxFollowsAContainerThatChangesElsewhere() throws {
        let page: LayoutTestPage = makePage()
        let old: Rect = try rect(page, "y")
        try set(page, "intro", "height", "200px")
        #expect(try rect(page, "y").top > old.top + 50)
        let right: Rect = try rect(page, "x")
        try set(page, "a", "width", "300px")
        #expect(try rect(page, "x").right == right.right - 100)
    }

    @Test func theWindowGetsNarrowerAndWider() {
        let page: LayoutTestPage = makePage()
        for width: CGFloat in [300, 150, 1000] {
            page.frame.setViewport(width: width, height: 600)
            page.frame.setNeedsViewportResize()
            page.frame.render()
            expectSettled(page)
        }
    }

    @Test func aFewRandomChanges() throws {
        try RandomLayoutPage.absoluteBoxes.change(times: 30, seed: 7)
    }

    @Test func aStillPageDoesNoWork() throws {
        let page: LayoutTestPage = makePage()
        try set(page, "g1", "color", "red")
        profiler.reset()
        page.frame.setNeedsLayout()
        page.frame.render()
        #expect(profiler.snapshot()["layout.rebuilt"] == nil)
    }
}
