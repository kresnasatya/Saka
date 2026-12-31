import Testing

@testable import Engine

@Suite struct StyleRecordSizeTests {
    @Test func styleNodeStaysSmall() {
        #expect(MemoryLayout<StyleNode>.stride <= 104)
    }
}
