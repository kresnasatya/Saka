import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GridItemLayoutTests {
    private let checkbox: String = #"<html><body><label id="l"><input type="checkbox"><span id="mark"></span><span id="t">Verify</span></label></body></html>"#

    private func makePage(_ container: String) -> LayoutTestPage {
        return LayoutTestPage(html: checkbox, rules: """
            html, body { display: block; } #l { display: \(container); } input { position: absolute; opacity: 0; }
            #mark { box-sizing: border-box; border: 2px solid black; width: 24px; height: 24px; }
            """)
    }

    // CSS Grid 1 §6.1: a checkbox drawn with a span keeps the size the page gives it.
    @Test func anItemHasTheSizeOfItsStyle() throws {
        let page: LayoutTestPage = makePage("grid")
        let markElement: ElementRef = try #require(page.firstElement(id: "mark"))
        let mark: LayoutID = try #require(page.firstBlockID(in: markElement))
        #expect(page.tree.width(mark) == 20)
        #expect(page.tree.height(mark) == 20)
        let textElement: ElementRef = try #require(page.firstElement(id: "t"))
        let text: LayoutID = try #require(page.firstBlockID(in: textElement))
        #expect(page.tree.y(text) == page.tree.y(mark) + 22)
    }

    @Test func aGridAppearsAndDisappears() throws {
        let page: LayoutTestPage = makePage("block")
        let label: ElementRef = try #require(page.firstElement(id: "l"))
        let mark: ElementRef = try #require(page.firstElement(id: "mark"))
        #expect(page.firstBlockID(in: mark) == nil)
        for (value, isBlock) in [("grid", true), ("block", false), ("grid", true)] {
            setInlineStyle(label, property: "display", value: value)
            page.frame.setNeedsStyle(label.ref)
            page.frame.render()
            let blocks: [LayoutID] = treeToList(page.tree, page.tree.rootID).filter({ page.tree.isBlock($0) && page.tree.domID(of: $0) == mark.ref.id && !page.tree.hasExtraNodes($0) })
            #expect(!blocks.isEmpty == isBlock, "display: \(value)")
        }
    }
}
