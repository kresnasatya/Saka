import Testing

@testable import Engine

@Suite struct RequestOrderTests {
    private let key: CacheKey = CacheKey(WebURL("https://a.example/a"), by: .user)!
    private let other: CacheKey = CacheKey(WebURL("https://a.example/b"), by: .user)!

    @Test func answersInOrderAllCount() {
        var order: RequestOrder = RequestOrder()
        let first: RequestOrder.Ticket = order.begin(key)
        let second: RequestOrder.Ticket = order.begin(key)
        let firstCounts: Bool = order.finish(first)
        #expect(firstCounts)
        let secondCounts: Bool = order.finish(second)
        #expect(secondCounts)
        #expect(order.isEmpty)
    }

    @Test func onlyOlderAnswersOfTheSameKeyAreIgnored() {
        var order: RequestOrder = RequestOrder()
        let old: RequestOrder.Ticket = order.begin(key)
        let unrelated: RequestOrder.Ticket = order.begin(other)
        let new: RequestOrder.Ticket = order.begin(key)
        let newCounts: Bool = order.finish(new)
        #expect(newCounts)
        let oldCounts: Bool = order.finish(old)
        #expect(!oldCounts)
        let unrelatedCounts: Bool = order.finish(unrelated)
        #expect(unrelatedCounts)
        #expect(order.isEmpty)
    }

    @Test func aFailedRequestDoesNotStopAnOlderOne() {
        var order: RequestOrder = RequestOrder()
        let old: RequestOrder.Ticket = order.begin(key)
        let failed: RequestOrder.Ticket = order.begin(key)
        order.abandon(failed)
        let oldCounts: Bool = order.finish(old)
        #expect(oldCounts)
        #expect(order.isEmpty)
    }

    @Test func whatWasOpenWhenTheCacheIsEmptiedNoLongerCounts() {
        var order: RequestOrder = RequestOrder()
        let download: RequestOrder.Ticket = order.begin(key)
        let reading: RequestOrder.Ticket = order.begin(key)
        order.outdateOpenRequests()
        let new: RequestOrder.Ticket = order.begin(key)

        let downloadCounts: Bool = order.finish(download)
        let isUnchangedForReader: Bool = order.abandon(reading)
        let newCounts: Bool = order.finish(new)
        #expect(!downloadCounts)
        #expect(!isUnchangedForReader)
        #expect(newCounts)
        #expect(order.isEmpty)
    }

    @Test func aReaderKnowsWhenSomethingArrivedMeanwhile() {
        var order: RequestOrder = RequestOrder()
        let download: RequestOrder.Ticket = order.begin(key)
        let reading: RequestOrder.Ticket = order.begin(key)
        let downloadCounts: Bool = order.finish(download)
        #expect(downloadCounts)
        let readingCounts: Bool = order.abandon(reading)
        #expect(!readingCounts)

        let alone: RequestOrder.Ticket = order.begin(key)
        let aloneCounts: Bool = order.abandon(alone)
        #expect(aloneCounts)
        #expect(order.isEmpty)
    }
}
