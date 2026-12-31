import Testing

@testable import Engine

@Suite struct LayoutRecordSizeTests {
    @Test func layoutNodeStaysSmall() {
        #expect(MemoryLayout<LayoutNode>.stride <= 616)
    }

    @Test func inlineTextItemStaysSmall() {
        #expect(MemoryLayout<InlineTextItem>.stride <= 200)
    }

    @Test func fontStaysSmall() {
        #expect(MemoryLayout<BrowserFont>.stride <= 56)
    }

    @Test func dependencyKeyStaysSmall() {
        #expect(MemoryLayout<FieldKey>.stride <= 16)
    }

    @Test func layoutLinkStaysSmall() {
        #expect(MemoryLayout<LayoutID?>.stride <= 16)
    }
}
