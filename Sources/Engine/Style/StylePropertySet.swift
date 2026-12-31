// MARK: - StylePropertySet

struct StylePropertySet: Hashable, Sendable {
    private var low: UInt64 = 0
    private var high: UInt64 = 0

    private static func bit(of property: StyleProperty) -> (low: UInt64, high: UInt64) {
        let index: UInt64 = UInt64(property.rawValue)
        return index < 64 ? (1 << index, 0) : (0, 1 << (index - 64))
    }

    var count: Int { return low.nonzeroBitCount + high.nonzeroBitCount }
}

// MARK: - SetAlgebra

extension StylePropertySet: SetAlgebra {
    var isEmpty: Bool { return low | high == 0 }

    func contains(_ property: StyleProperty) -> Bool {
        let bit: (low: UInt64, high: UInt64) = Self.bit(of: property)
        return (low & bit.low) | (high & bit.high) != 0
    }

    @discardableResult
    mutating func insert(_ property: StyleProperty) -> (inserted: Bool, memberAfterInsert: StyleProperty) {
        let isNew: Bool = !contains(property)
        let bit: (low: UInt64, high: UInt64) = Self.bit(of: property)
        low |= bit.low
        high |= bit.high
        return (isNew, property)
    }

    @discardableResult
    mutating func update(with property: StyleProperty) -> StyleProperty? {
        return insert(property).inserted ? nil : property
    }

    @discardableResult
    mutating func remove(_ property: StyleProperty) -> StyleProperty? {
        guard contains(property) else { return nil }
        let bit: (low: UInt64, high: UInt64) = Self.bit(of: property)
        low &= ~bit.low
        high &= ~bit.high
        return property
    }

    func isDisjoint(with other: StylePropertySet) -> Bool {
        return (low & other.low) | (high & other.high) == 0
    }

    mutating func formUnion(_ other: StylePropertySet) {
        low |= other.low
        high |= other.high
    }

    mutating func formIntersection(_ other: StylePropertySet) {
        low &= other.low
        high &= other.high
    }

    mutating func formSymmetricDifference(_ other: StylePropertySet) {
        low ^= other.low
        high ^= other.high
    }

    mutating func subtract(_ other: StylePropertySet) {
        low &= ~other.low
        high &= ~other.high
    }

    func union(_ other: StylePropertySet) -> StylePropertySet {
        var result: StylePropertySet = self
        result.formUnion(other)
        return result
    }

    func intersection(_ other: StylePropertySet) -> StylePropertySet {
        var result: StylePropertySet = self
        result.formIntersection(other)
        return result
    }

    func symmetricDifference(_ other: StylePropertySet) -> StylePropertySet {
        var result: StylePropertySet = self
        result.formSymmetricDifference(other)
        return result
    }
}

// MARK: - Sequence

extension StylePropertySet: Sequence {
    struct Iterator: IteratorProtocol {
        fileprivate var low: UInt64
        fileprivate var high: UInt64

        mutating func next() -> StyleProperty? {
            if low != 0 {
                let index: Int = low.trailingZeroBitCount
                low &= low - 1
                return StyleProperty(rawValue: UInt8(index))
            }
            guard high != 0 else { return nil }
            let index: Int = high.trailingZeroBitCount
            high &= high - 1
            return StyleProperty(rawValue: UInt8(64 + index))
        }
    }

    func makeIterator() -> Iterator {
        return Iterator(low: low, high: high)
    }
}
