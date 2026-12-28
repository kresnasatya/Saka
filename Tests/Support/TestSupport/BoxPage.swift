import Foundation
import Testing

@testable import Engine

// MARK: - BoxPage

@MainActor
struct BoxPage {
    let page: LayoutTestPage

    init(_ html: String, _ css: String) {
        self.page = LayoutTestPage(
            html: "<html><body><div id=\"c\">\(html)</div></body></html>",
            rules: "html { width: 600px; } html, body, div, p { display: block; margin: 0; padding: 0; } #c { width: 400px; } #k { height: 50px; } \(css)"
        )
    }

    func box(_ id: String) throws -> LayoutID {
        return try #require(page.firstElement(id: id)?.ref.layoutID)
    }

    func place(_ id: String = "x", in container: String = "c") throws -> [CGFloat] {
        let rect: Rect = page.tree.selfRect(try box(id))
        let outer: Rect = page.tree.selfRect(try box(container))
        return [rect.left - outer.left, rect.top - outer.top, rect.right - rect.left, rect.bottom - rect.top]
    }

    func set(_ id: String, _ property: String, _ value: String) throws {
        let element: ElementRef = try #require(page.firstElement(id: id))
        setInlineStyle(element, property: property, value: value)
        page.frame.setNeedsStyle(element.ref)
        page.frame.render()
    }

    func expectSettled(sourceLocation: SourceLocation = #_sourceLocation) {
        expectAllLayoutFieldsClean(page.tree, sourceLocation: sourceLocation)
        expectIncrementalMatchesFull(page, sourceLocation: sourceLocation)
    }
}
