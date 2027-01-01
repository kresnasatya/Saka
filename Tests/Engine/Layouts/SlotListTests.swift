import Testing

@testable import Engine

struct SlotListTests {
    @Test func onlyAReleasedSlotIsTaken() {
        var slots: SlotList = SlotList()
        slots.add()
        slots.add()
        #expect(slots.take() == nil)
        slots.release(1)
        #expect(slots.take() == 1)
        #expect(slots.take() == nil)
    }

    @Test func everyReleaseStartsAGeneration() {
        var slots: SlotList = SlotList()
        slots.add()
        slots.add()
        let first: UInt32 = slots.generation(of: 0)
        slots.release(0)
        let second: UInt32 = slots.generation(of: 0)
        #expect(slots.take() == 0)
        #expect(slots.generation(of: 0) == second)
        slots.release(0)
        #expect(Set([first, second, slots.generation(of: 0)]).count == 3)
        #expect(slots.generation(of: 1) == first)
    }

    @Test func manySlotsAreEachTakenOnce() {
        var slots: SlotList = SlotList()
        for _ in 0..<50 { slots.add() }
        for index: Int in stride(from: 0, to: 50, by: 2) { slots.release(index) }
        var taken: [Int] = []
        while let index: Int = slots.take() { taken.append(index) }
        #expect(taken.sorted() == Array(stride(from: 0, to: 50, by: 2)))
    }
}
