import Testing

@testable import Engine

@Suite struct LayoutFieldTests {
    @Test func everyFieldHasItsOwnBit() {
        let masks: [UInt16] = LayoutField.allCases.map({ $0.mask })
        #expect(masks.allSatisfy({ $0.nonzeroBitCount == 1 }))
        #expect(Set(masks).count == LayoutField.allCases.count)
        #expect(LayoutField.allMask.nonzeroBitCount == LayoutField.allCases.count)
    }

    @Test func aFieldIsStoredAsANumberAndShownAsText() {
        #expect(MemoryLayout<LayoutField.RawValue>.size == 1)
        #expect(LayoutField.inlineContent.name == "inlineContent")
        #expect(FieldKey.layout(LayoutID(raw: 1), .ascent).description == "ascent")
    }
}
