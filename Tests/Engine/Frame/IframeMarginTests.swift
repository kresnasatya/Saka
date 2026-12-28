import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct IframeMarginTests {
    private func box(_ page: IframePage, _ tag: String) throws -> Rect {
        page.child.settleLayout()
        let tree: LayoutTree = try #require(page.child.document)
        let element: ElementRef = try #require(treeToList(page.child.nodes).compactMap({ $0.element }).first(where: { $0.tag == tag }))
        return tree.selfRect(try #require(element.ref.layoutID))
    }

    // HTML §15.3.2: a page has a margin of 8 pixels, unless it says otherwise.
    @Test(arguments: [("", 8), ("<style>body { margin: 0 }</style>", 0), ("<style>body { margin: 0 3px; }</style>", 3)] as [(String, CGFloat)])
    func aFramedPageStartsAtItsEdge(head: String, margin: CGFloat) async throws {
        let inner: String = "<html><head>\(head)</head><body><div>inner</div></body></html>"
        try await IframePage.open(.sameOrigin, attributes: "width=\"300\" height=\"65\"", files: ["/inner": inner]) { page in
            let rect: Rect = try box(page, "div")
            #expect(rect.left == margin)
            #expect(rect.right == 300 - margin)
            #expect(rect.top == (head.contains("0 3px") ? 0 : margin))
            #expect(page.child.maxScroll == 0)
        }
    }

    @Test func aRowAsTallAsTheFrameFits() async throws {
        let inner: String = "<html><head><style>body { margin: 0 } #r { display: flex; align-items: center; height: 65px } i { width: 24px; height: 24px }</style></head><body><div id=\"r\"><i></i></div></body></html>"
        try await IframePage.open(.sameOrigin, attributes: "width=\"300\" height=\"65\"", files: ["/inner": inner]) { page in
            let item: Rect = try box(page, "i")
            #expect(item.top == 20.5)
            #expect(page.child.maxScroll == 0)
        }
    }

    @Test func theWindowKeepsItsMargin() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.tab.rootFrame.settleLayout()
            let tree: LayoutTree = try #require(page.tab.rootFrame.document)
            #expect(tree.x(tree.rootID) == HSTEP)
            #expect(tree.y(tree.rootID) == VSTEP)
        }
    }
}
