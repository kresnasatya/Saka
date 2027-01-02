import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct RandomSpacingTests {
    @Test(arguments: 1...30 as ClosedRange<UInt64>)
    func percentagesWithSeedsUpTo30(seed: UInt64) throws {
        try RandomLayoutPage.percentSpacing.change(times: 150, seed: seed)
    }

    @Test(arguments: 31...60 as ClosedRange<UInt64>)
    func percentagesWithSeedsFrom31(seed: UInt64) throws {
        try RandomLayoutPage.percentSpacing.change(times: 150, seed: seed)
    }
}
