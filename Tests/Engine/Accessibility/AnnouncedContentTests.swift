import Testing

@testable import Engine
@testable import TestSupport

@Suite struct AnnouncedContentTests {
    private static let page: NodeKey = NodeKey(document: DocumentID(raw: 1), node: NodeID(raw: 4))
    private static let frame: NodeKey = NodeKey(document: DocumentID(raw: 2), node: NodeID(raw: 4))

    @Test func aFreedNodeIsForgottenInItsOwnDocumentOnly() {
        var announced: AnnouncedContent = Self.both(focus: Self.page)
        announced.forget([NodeID(raw: 4)], of: DocumentID(raw: 1))
        Self.expectOnlyFrame(announced)
    }

    @Test func aDocumentThatIsGoneIsForgotten() {
        var announced: AnnouncedContent = Self.both(focus: Self.page)
        announced.keepOnly([DocumentID(raw: 2)])
        Self.expectOnlyFrame(announced)
    }

    @Test func theFocusOfAnotherDocumentStays() {
        var announced: AnnouncedContent = Self.both(focus: Self.frame)
        announced.forget([NodeID(raw: 4)], of: DocumentID(raw: 1))
        #expect(announced.focus == Self.frame)
    }

    private static func both(focus: NodeKey) -> AnnouncedContent {
        return AnnouncedContent(liveTexts: [page: "page", frame: "frame"], alerts: [page: "page", frame: "frame"], focus: focus)
    }

    private static func expectOnlyFrame(_ announced: AnnouncedContent) {
        #expect(announced.liveTexts == [frame: "frame"])
        #expect(announced.alerts == [frame: "frame"])
        #expect(announced.focus == nil)
    }
}
