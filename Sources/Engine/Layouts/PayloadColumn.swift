import Foundation

// MARK: - PayloadColumn

struct PayloadColumn<Value> {
    private var values: [Value] = []
    private var free: [PayloadSlot] = []
    private let empty: Value

    var count: Int { return values.count }

    init(empty: Value) {
        self.empty = empty
    }

    mutating func add(_ value: Value) -> PayloadSlot {
        guard let slot: PayloadSlot = free.popLast() else {
            values.append(value)
            return PayloadSlot(raw: UInt32(values.count - 1))
        }
        self[slot] = value
        return slot
    }

    mutating func remove(_ slot: PayloadSlot) {
        self[slot] = empty
        free.append(slot)
    }

    subscript(slot: PayloadSlot) -> Value {
        _read { yield values[Int(slot.raw)] }
        _modify { yield &values[Int(slot.raw)] }
    }
}

// MARK: - PayloadSlot

struct PayloadSlot: Hashable {
    let raw: UInt32
}
