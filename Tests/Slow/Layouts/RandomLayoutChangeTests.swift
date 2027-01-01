import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct RandomLayoutChangeTests {
    @Test func sizeLimitsChangeAtRandom() throws {
        try RandomLayoutPage.sizeLimits.change(times: 250, seed: 11)
    }

    @Test func absoluteBoxesChangeAtRandom() throws {
        try RandomLayoutPage.absoluteBoxes.change(times: 120, seed: 7)
    }

    @Test(arguments: RandomLayoutPage.flexBoxStyles)
    func flexBoxesChangeAtRandom(box: String) throws {
        try RandomLayoutPage.flexBoxes(box).change(times: 200, seed: 5)
    }

    @Test(arguments: [1, 2, 3, 4] as [UInt64])
    func formattingContextsChangeAtRandom(seed: UInt64) throws {
        for page: RandomLayoutPage in RandomLayoutPage.formattingContexts { try page.change(times: 80, seed: seed) }
    }

    @Test(arguments: 0..<24)
    func boxesAreNotMixedUp(seed: Int) {
        SlotReusePage().changeAtRandom(times: 14, seed: seed)
    }
}
