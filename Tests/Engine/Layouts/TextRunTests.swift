import Foundation
import Testing

@testable import Engine

@Suite @MainActor struct TextRunTests {
    private static let words: [String] = [
        "plain", "caf\u{e9}", "\u{1F44D}\u{1F3FD}", "\u{301}accent", "\u{65E5}\u{672C}", "\u{1F468}\u{200D}\u{1F469}", "end",
    ]

    @Test func everyRangeIsItsWordsJoinedBySpaces() {
        let run: TextRun = Self.run(of: Self.words.map({ Self.text($0) }))
        for start in Self.words.indices {
            for count in 1...(Self.words.count - start) {
                let expected: String = Self.words[start..<(start + count)].joined(separator: " ")
                let actual: String = run.string(start: start, count: count)
                #expect(Array(actual.unicodeScalars) == Array(expected.unicodeScalars), "\(start)+\(count)")
            }
        }
    }

    @Test func itemsWithoutTextAddNothing() {
        let run: TextRun = Self.run(of: [Self.text("one"), .lineBreak(NodeID(raw: 0)), Self.text("two")])
        #expect(run.string(start: 1, count: 1) == "")
        #expect(run.string(start: 0, count: 2) == "one")
        #expect(run.string(start: 0, count: 3) == "one two")
    }

    @Test func rangesOutsideTheItemsAreSafe() {
        let run: TextRun = Self.run(of: [Self.text("one"), Self.text("two")])
        #expect(run.string(start: 0, count: 0) == "")
        #expect(run.string(start: 1, count: 5) == "one two")
        #expect(run.string(start: -1, count: 1) == "one two")
    }

    // MARK: - Helpers

    private static func run(of items: [InlineItem]) -> TextRun {
        return TextRun(items: items)
    }

    private static func text(_ word: String) -> InlineItem {
        let dom: DOMTree = HTMLParser(body: "<p>x</p>").parse()
        let node: LayoutDOMView = LayoutDOMView(inputs: LayoutInputsBuilder.build(dom: dom), id: dom.root)
        let run: InlineTextRun = InlineTextRun(node: node, lineFont: LineFont(font: inlineDefaultFont, extent: InlineExtent(inlineDefaultFont)), whiteSpace: .normal, isAbbr: false)
        return .text(InlineTextItem(run: run, payload: TextPayload(word: word, display: nil, fontOverride: nil), spacing: InlineSpacing(space: .own, breaksBefore: true)))
    }
}
