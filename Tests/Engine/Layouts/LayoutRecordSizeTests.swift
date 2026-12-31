import Testing

@testable import Engine

@Suite struct LayoutRecordSizeTests {
    @Test func layoutNodeStaysSmall() {
        #expect(MemoryLayout<LayoutNode>.stride <= 120)
    }

    @Test func inlineTextItemStaysSmall() {
        #expect(MemoryLayout<InlineTextItem>.stride <= 104)
    }

    @Test func fontStaysSmall() {
        #expect(MemoryLayout<BrowserFont>.stride <= 8)
    }

    @Test func dependencyKeyStaysSmall() {
        #expect(MemoryLayout<FieldKey>.stride <= 4)
    }

    @Test func layoutLinkStaysSmall() {
        #expect(MemoryLayout<LayoutID?>.stride <= 8)
    }
}
