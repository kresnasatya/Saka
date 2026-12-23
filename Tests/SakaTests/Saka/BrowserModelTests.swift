import Combine
import Engine
import Testing

@testable import Saka

@Suite(.serialized)
@MainActor
struct BrowserModelTests {
    @Test func browserChangesReachSwiftUIBeforeTheyHappen() {
        let model: BrowserModel = BrowserModel()
        defer { model.browser.stopAnimationTimer() }
        var tabCounts: [Int] = []
        let subscription: AnyCancellable = model.objectWillChange.sink { [unowned model] _ in
            tabCounts.append(model.browser.tabs.count)
        }
        defer { subscription.cancel() }

        model.browser.newTab(WebURL("about:blank"))

        #expect(tabCounts.contains(0))
        #expect(!tabCounts.contains(1))
    }

    @Test func modelAndBrowserAreReleasedTogether() {
        weak var releasedModel: BrowserModel?
        weak var releasedBrowser: Browser?
        do {
            let model: BrowserModel = BrowserModel()
            releasedModel = model
            releasedBrowser = model.browser
        }
        #expect(releasedModel == nil)
        #expect(releasedBrowser == nil)
    }
}
