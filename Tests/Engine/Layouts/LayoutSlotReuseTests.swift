import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LayoutSlotReuseTests {
    @Test(arguments: 0..<2)
    func aFewRandomChangesDoNotMixUpBoxes(seed: Int) {
        SlotReusePage().changeAtRandom(times: 14, seed: seed)
    }
}
