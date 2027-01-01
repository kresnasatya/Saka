// MARK: - PageLoad

@MainActor
final class PageLoad {
    private weak var tab: TabContent?
    private var work: PageWork? = nil
    private var isEnded: Bool = false

    init(tab: TabContent) {
        self.tab = tab
        tab.loadStarted()
        tab.browser?.measure.start("BrowserTab.load")
    }

    func next(_ work: PageWork?) {
        self.work = work
    }

    func cancel() {
        work?.cancel()
        end()
    }

    func end() {
        guard !isEnded else { return }
        isEnded = true
        work = nil
        tab?.browser?.measure.stop("BrowserTab.load")
        tab?.loadEnded()
    }
}
