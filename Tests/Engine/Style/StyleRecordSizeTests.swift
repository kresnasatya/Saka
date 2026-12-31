import Testing

@testable import Engine

@Suite struct StyleRecordSizeTests {
    @Test func styleFieldsStaySmall() {
        #expect(MemoryLayout<StyleFields>.stride <= 88)
    }

    @Test func styleNodeStaysSmall() {
        #expect(MemoryLayout<StyleNode>.stride <= 104)
    }
}
