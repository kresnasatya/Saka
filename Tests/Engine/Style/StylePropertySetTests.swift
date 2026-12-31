import Testing

@testable import Engine

@Suite struct StylePropertySetTests {
    @Test func everyPropertyHasItsOwnPlace() {
        for property: StyleProperty in StyleProperty.allCases {
            var set: StylePropertySet = []
            #expect(set.insert(property).inserted)
            #expect(!set.insert(property).inserted)
            #expect(set.count == 1 && set.contains(property) && Array(set) == [property])
            #expect(StyleProperty.allCases.filter({ set.contains($0) }) == [property])
            #expect(set.remove(property) == property)
            #expect(set.isEmpty && set.remove(property) == nil)
        }
        #expect(StyleProperty.allCases.count > 64)
    }

    @Test func iterationFollowsTheOrderOfTheProperties() {
        #expect(Array(StyleProperty.all) == StyleProperty.allCases)
        #expect(Array(StylePropertySet([.filter, .display, .lineHeight])) == [.display, .lineHeight, .filter])
        #expect(Array(StylePropertySet()).isEmpty)
    }

    @Test func setsCombineInBothWords() {
        let first: StylePropertySet = [.display, .width, .opacity]
        let second: StylePropertySet = [.width, .opacity, .filter]
        #expect(first.union(second) == [.display, .width, .opacity, .filter])
        #expect(first.intersection(second) == [.width, .opacity])
        #expect(first.symmetricDifference(second) == [.display, .filter])
        #expect(first.subtracting(second) == [.display])
        #expect(!first.isDisjoint(with: [.opacity]) && !first.isDisjoint(with: [.display]))
        #expect(first.isDisjoint(with: [.height, .filter]))
        #expect(first != second)
    }

    @Test func itTakesTwoWords() {
        #expect(MemoryLayout<StylePropertySet>.stride == 16)
    }
}
