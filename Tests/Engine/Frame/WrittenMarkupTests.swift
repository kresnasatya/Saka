import Testing

@testable import Engine

@Suite
@MainActor
struct WrittenMarkupTests {
    @Test func writingToACopyLeavesTheOriginalAlone() throws {
        let dom: DOMTree = DOMTree()
        let body: NodeID = dom.createElement(tag: "body", attributes: [:])
        dom.append(body, to: dom.root)
        var markup: WrittenMarkup = WrittenMarkup(at: WrittenMarkup.Place(parent: body, end: nil, isPage: false))
        let first: WrittenMarkup.Change = markup.append("<p>a", to: dom)
        let paragraph: NodeID = try #require(first.added.first)

        var copy: WrittenMarkup = markup
        _ = copy.append("</p>", to: dom)
        let next: WrittenMarkup.Change = markup.append("b", to: dom)

        #expect(next.added.isEmpty)
        #expect(dom.children(of: body) == [paragraph])
        #expect(dom.children(of: paragraph).compactMap({ dom.text($0)?.text }) == ["ab"])
    }
}
