import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct EditableCaretTests {
    private func focusedPage(_ content: String) throws -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<div id=\"edit\" contenteditable=\"true\">\(content)</div>",
            rules: "body, div, p { display: block; } #edit { width: 300px; min-height: 20px; }"
        )
        let edit: ElementRef = try #require(page.firstElement(id: "edit"))
        page.frame.focusElement(edit)
        page.frame.render()
        return page
    }

    private func caret(_ tree: LayoutTree, _ id: LayoutID) throws -> Point {
        var items: [DisplayOp] = []
        CommittedGeometry.read({ tree.blockPaintCaret(id, into: &items) })
        try #require(items.count == 1)
        guard case .line(let from, _, _, _) = items[0] else { throw CaretMissing() }
        return from
    }

    private struct CaretMissing: Error {}

    private func editBlock(_ page: LayoutTestPage) throws -> LayoutID {
        return try #require(page.firstElement(id: "edit")?.ref.layoutID)
    }

    private func textEnd(_ page: LayoutTestPage, _ id: String) throws -> Point {
        let element: ElementRef = try #require(page.firstElement(id: id))
        let text: LayoutID = try #require(page.firstTextID(in: element))
        return Point(x: page.tree.x(text) + page.tree.textTextWidth(text), y: page.tree.y(text))
    }

    @Test func caretFollowsTheLastTextHoweverDeepItIs() throws {
        let page: LayoutTestPage = try focusedPage(
            "<p>one</p><div><p>longer text</p><div><p id=\"last\">two</p></div><div><div></div></div></div><div></div>"
        )
        #expect(try caret(page.tree, try editBlock(page)) == (try textEnd(page, "last")))
    }

    @Test func caretWithoutTextIsAtTheStart() throws {
        let page: LayoutTestPage = try focusedPage("<div><div></div></div>")
        let edit: LayoutID = try editBlock(page)
        #expect(try caret(page.tree, edit) == Point(x: page.tree.x(edit), y: page.tree.y(edit)))
    }

    @Test func caretFindsTextFiveThousandLevelsDown() async {
        await #expect(processExitsWith: .success) { try await Self.findDeepText(depth: 5000) }
    }

    // MARK: - Helpers

    private static func findDeepText(depth: Int) throws {
        let suite: EditableCaretTests = EditableCaretTests()
        let page: LayoutTestPage = try suite.focusedPage("<p id=\"last\">two</p>")
        let expected: Point = try suite.textEnd(page, "last")
        let edit: LayoutID = try suite.editBlock(page)
        var tree: LayoutTree = page.tree
        let content: [LayoutID] = tree.childrenIDs(of: edit)
        var parent: LayoutID = edit
        for _ in 0..<depth {
            let id: LayoutID = tree.append(kind: .block(BlockData()), dom: tree.dom.root, parent: parent, previous: nil)
            tree.setChildren([id], of: parent)
            parent = id
        }
        tree.setChildren(content, of: parent)
        var items: [DisplayOp] = []
        withStackUsed(mostOfTheStack, {
            CommittedGeometry.read({ tree.blockPaintCaret(edit, into: &items) })
        })
        guard case .line(let from, _, _, _) = try #require(items.first) else { throw CaretMissing() }
        #expect(from == expected)
    }
}
