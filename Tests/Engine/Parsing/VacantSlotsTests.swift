import Testing

@testable import Engine

struct VacantSlotsTests {
    @Test func aNewListHasNothingToGive() {
        var slots: VacantSlots = VacantSlots()
        #expect(slots.take() == nil)
        slots.reuseRested()
        #expect(slots.take() == nil)
    }

    @Test func aNumberRestsUntilItMayBeReused() {
        var slots: VacantSlots = VacantSlots()
        slots.rest(3)
        slots.rest(5)
        #expect(slots.take() == nil)
        slots.reuseRested()
        #expect(Set([slots.take(), slots.take()]) == [3, 5])
        #expect(slots.take() == nil)
    }

    @Test func whatRestsLaterWaitsForTheNextTurn() {
        var slots: VacantSlots = VacantSlots()
        slots.rest(1)
        slots.reuseRested()
        slots.rest(2)
        #expect(slots.take() == 1)
        #expect(slots.take() == nil)
        slots.reuseRested()
        #expect(slots.take() == 2)
    }

    @Test func whatNobodyTookStaysReady() {
        var slots: VacantSlots = VacantSlots()
        slots.rest(1)
        slots.reuseRested()
        slots.rest(2)
        slots.reuseRested()
        #expect(Set([slots.take(), slots.take()]) == [1, 2])
        #expect(slots.take() == nil)
    }
}
