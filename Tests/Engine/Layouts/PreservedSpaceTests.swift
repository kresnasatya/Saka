import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PreservedSpaceTests {
    private static let rules: String = "body, div { display: block; } #t { font-family: monospace; font-size: 10px; white-space: pre-wrap; width: 62px; } .pre { white-space: pre; }"

    // CSS Text 3 §3 and §4.1.2: ten characters fit into a line.
    @Test(arguments: [
        ("aaaa bbbb cccc", ["aaaa bbbb ", "cccc"]), ("aaaa  bbbbb", ["aaaa  ", "bbbbb"]), ("aaaaa bbbb   cc", ["aaaaa bbbb   ", "cc"]), ("  aa bb", ["  aa bb"]),
        ("aa\n  bb", ["aa", "  bb"]), ("aaaaaaaaaaaaaa bb", ["aaaaaaaaaaaaaa ", "bb"]), ("aaaa <b>bbbb</b> <i>cccc</i>", ["aaaa bbbb ", "cccc"]), ("aaaa <b>bb</b>cccccc", ["aaaa ", "bbcccccc"]),
        ("aaaaaaaaaa ", ["aaaaaaaaaa "]),
    ])
    func linesWrapAndSpacesStay(html: String, lines: [String]) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div id=t>\(html)</div>", rules: Self.rules)
        let found: [String] = try Self.lines(of: page)
        #expect(found == lines)
    }

    @Test func textThatMustNotWrapStaysWhole() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<div id=t class=pre style='white-space: pre'>aaaa  bbbb cccc</div>", rules: Self.rules)
        let found: [String] = try Self.lines(of: page)
        #expect(found == ["aaaa  bbbb cccc"])
    }

    @Test func aBoxAsWideAsItsWordsHasTheWidestWord() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<div><div id=t style='float: left; width: auto'>aa bbbbbb cc</div></div>", rules: Self.rules + " body { width: 40px; }"
        )
        let found: [String] = try Self.lines(of: page)
        #expect(found == ["aa ", "bbbbbb ", "cc"])
    }

    private static func lines(of page: LayoutTestPage) throws -> [String] {
        let box: ElementRef = try #require(page.firstElement(id: "t"))
        return page.lineIDs(in: box).map({ (line: LayoutID) -> String in
            if let boxes: [InlineBox] = page.tree.currentInlineBoxes(line) { return boxes.map({ page.tree.inlineText($0) }).joined() }
            return treeToList(page.tree, line).filter({ page.tree.isText($0) }).map({ page.tree[text: $0].payload.word }).joined()
        })
    }
}
