// MARK: - SlotList

struct SlotList {
    private var free: [UInt32] = []
    private var generations: [UInt32] = []

    mutating func take() -> Int? {
        return free.popLast().map({ Int($0) })
    }

    mutating func add() {
        generations.append(0)
    }

    mutating func release(_ index: Int) {
        generations[index] &+= 1
        free.append(UInt32(index))
    }

    func generation(of index: Int) -> UInt32 {
        return generations[index]
    }
}
