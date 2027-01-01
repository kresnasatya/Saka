import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §6.8.1
@Suite(.serialized)
@MainActor
struct EditableCaretTests {
    @Test func theCaretFollowsTheText() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<p id=edit contenteditable=true>hello</p>",
            rules: "body { display: block; } p { display: block; width: 300px; }"
        )
        let editable: ElementRef = try #require(page.firstElement(id: "edit"))
        let text: TextRef = try #require(editable.children.first?.text)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))

        page.frame.focusElement(editable)
        page.frame.render()
        let before: CGFloat = try #require(Self.caretX(in: page.frame))

        page.tab.type("x")
        page.frame.render()
        let after: CGFloat = try #require(Self.caretX(in: page.frame))

        #expect(text.text.hasSuffix("x"))
        #expect(after > before)
        expectIncrementalMatchesFull(page)
    }

    private static func caretX(in frame: Frame) -> CGFloat? {
        frame.setNeedsPaint()
        frame.paint()
        return frame.displayList.reversed().lazy.compactMap({ (op: DisplayOp) -> CGFloat? in
            if case .line(let from, _, let color, _) = op, color == BrowserColor(cssName: "red") { return from.x }
            return nil
        }).first
    }
}
