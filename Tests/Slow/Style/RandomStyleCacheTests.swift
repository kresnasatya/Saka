import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct RandomStyleCacheTests {
    @Test(arguments: 0..<40)
    func aPageLooksTheSameWithoutTheCache(seed: Int) {
        StyleCachePage.expectRandomPageLooksTheSameWithoutTheCache(seed: seed)
    }
}
