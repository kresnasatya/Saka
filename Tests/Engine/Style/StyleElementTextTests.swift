import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StyleElementTextTests {
    @Test(arguments: [("p { width: 90px; }", 90), ("", nil)] as [(String, Int?)])
    func newTextInAStyleElementCounts(text: String, width: Int?) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><head><style id=s>p { width: 50px; }</style></head><body><p>x</p></body></html>", rules: "")
        #expect(page.frame.replaceChildren(of: page.node("s"), with: text.isEmpty ? [] : [page.frame.dom.createText(text)]) == .done)
        page.frame.render()
        let style: ComputedStyle = try #require(page.firstElement(tag: "p")).style.computed
        #expect(style.box.size.width == width.map({ .px(CGFloat($0)) }))
    }
}
