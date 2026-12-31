import Testing

@testable import Engine

@Suite struct PaintRecordSizeTests {
    @Test func paintNodeStaysSmall() {
        #expect(MemoryLayout<PaintNode>.stride <= 1952)
    }
}
