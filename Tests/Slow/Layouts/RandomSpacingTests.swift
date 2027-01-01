import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct RandomSpacingTests {
    @Test(arguments: 1...60 as ClosedRange<UInt64>)
    func manyPercentages(seed: UInt64) throws {
        try RandomLayoutPage.percentSpacing.change(times: 150, seed: seed)
    }
}
