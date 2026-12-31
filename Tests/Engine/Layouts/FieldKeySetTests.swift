import Testing

@testable import Engine

@Suite struct FieldKeySetTests {
    private static func key(_ raw: UInt32) -> FieldKey {
        return .layout(LayoutID(raw: raw), .width)
    }

    @Test func itBehavesLikeASet() {
        var random: SystemRandomNumberGenerator = SystemRandomNumberGenerator()
        var keys: FieldKeySet = []
        var expected: Set<FieldKey> = []
        for _ in 0..<2_000 {
            let key: FieldKey = Self.key(UInt32.random(in: 0..<60, using: &random))
            if Bool.random(using: &random) {
                keys.insert(key)
                expected.insert(key)
            } else {
                keys.remove(key)
                expected.remove(key)
            }
            #expect(keys.count == expected.count && keys.contains(key) == expected.contains(key))
        }
        #expect(Set(keys) == expected && Array(keys) == expected.sorted(by: { $0.raw < $1.raw }))
    }

    @Test func theOrderOfInsertionDoesNotMatter() {
        #expect(FieldKeySet([3, 1, 2, 3, 1].map({ Self.key($0) })) == [Self.key(1), Self.key(2), Self.key(3)])
        #expect(FieldKeySet([]).isEmpty)
    }

    @Test(arguments: [0, 1, 12_345, (1 << 24) - 1] as [UInt32])
    func aKeyKeepsWhatItNames(raw: UInt32) {
        for field: LayoutField in LayoutField.allCases {
            #expect(FieldKey.layout(LayoutID(raw: raw), field).target == .layout(LayoutID(raw: raw), field))
        }
        for property: StyleProperty in StyleProperty.allCases {
            #expect(FieldKey.style(NodeID(raw: raw), property).target == .style(NodeID(raw: raw), property))
        }
        let last: LayoutID = LayoutID(raw: (1 << 27) - 1)
        #expect(FieldKey.layout(last, .inlineContent).target == .layout(last, .inlineContent))
    }
}
