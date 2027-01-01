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

    static func percentSpacing() -> BoxPage {
        return BoxPage("""
            <div id=a style='padding: 2%'><p id=p style='margin: 3% 5%'>one <b id=b style='padding: 0 2%; margin-left: 1%'>two</b> three</p><div id=f style='float: left; margin: 2%; padding: 1%'>float</div><p>beside</p>\
            <div id=g style='display: grid; grid-template-columns: 1fr 2fr'><p id=g1 style='margin: 5%'>g</p><p id=g2 style='padding: 5%'>h</p></div><div id=x style='display: flex'><p id=x1 style='margin: 5%'>i</p><p id=x2 style='padding: 5%; flex: 1'>j</p></div>\
            <div id=t style='display: table'><div style='display: table-row'><p id=t1 style='display: table-cell; padding: 4%'>k</p><p style='display: table-cell'>l</p></div></div>\
            <div id=s style='position: absolute; right: 0; top: 5px; margin: 3%; padding: 3%'>abs</div><img id=i width=30 height=20 style='margin: 0 4%; padding: 2%'></div><p id=end>end</p>
            """, "b { display: inline; } #c { position: relative; }")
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
