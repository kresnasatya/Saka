import Foundation

// MARK: - Tab history

extension BrowserTab {
    public var canGoBack: Bool { step(by: -1) != nil }
    public var canGoForward: Bool { step(by: 1) != nil }

    public func goBack() {
        travel(by: -1)
    }

    public func goForward() {
        travel(by: 1)
    }

    var historyLength: Int { history.liveCount(isLive: { frame($0) != nil }) }

    // HTML §7.4.3 "traverse the history by a delta"
    func travel(by delta: Int) {
        guard let target: Int = step(by: delta) else { return }
        for frame: Frame in allFrames { rememberScroll(of: frame) }
        for (id, entry): (FrameID, SessionHistoryEntry) in history.move(to: target) {
            frame(id).map({ enter($0, entry, isBack: delta < 0) })
        }
        startTopLevelNavigation()
        browser?.navigationStateChanged()
    }

    func pageShown(in frame: Frame) {
        _ = history.commit(frame.links.id, at: frame.url!, by: frame.parentFrame?.initiator ?? .page(nil))
    }

    // MARK: - Same page

    // HTML §7.4.4 "URL and history update steps"
    func updateHistory(of frame: Frame, to url: WebURL, state: String, isPush: Bool) {
        moveInPage(frame, to: url, state: state, isPush: isPush)
        browser?.navigationStateChanged()
    }

    // HTML §7.4.2.3.3 "navigate to a fragment"
    func navigateToFragment(_ url: WebURL, in frame: Frame, replacing: Bool = false) {
        guard let old: WebURL = frame.url else { return }
        frame.cancelPageLoad()
        history.dropLoad(of: frame.links.id)
        moveInPage(frame, to: url, state: nil, isPush: !replacing && old.toString() != url.toString())
        if frame === rootFrame { startTopLevelNavigation() }
        frame.historyChanged(from: old)
        frame.jumpTo(url.fragment)
    }

    private func moveInPage(_ frame: Frame, to url: WebURL, state: String?, isPush: Bool) {
        if history.shown(in: frame.links.id) == nil { pageShown(in: frame) }
        rememberScroll(of: frame)
        if isPush {
            history.push(frame.links.id, at: url, state: state)
        } else {
            history.change(frame.links.id, { (entry: inout SessionHistoryEntry) in
                entry.url = url
                entry.state = state
            })
        }
        frame.setURL(url)
    }

    // MARK: - Helpers

    private func step(by delta: Int) -> Int? {
        return history.target(by: delta, isLive: { frame($0) != nil })
    }

    private func rememberScroll(of frame: Frame) {
        history.change(frame.links.id, { $0.scroll = frame.scroll })
    }

    // HTML §7.4.6.2 "update document for history step application"
    private func enter(_ frame: Frame, _ entry: SessionHistoryEntry, isBack: Bool) {
        let shown: SessionHistoryEntry? = history.shown(in: frame.links.id)
        guard shown?.document == entry.document else {
            if entry.payload != nil, isBack, !BrowserTab.confirmsResubmit() { return }
            history.beginAgain(frame.links.id, entry)
            return frame.load(entry.url, RequestContent(payload: entry.payload, by: entry.initiator), kind: .backForward)
        }
        frame.cancelPageLoad()
        history.show(entry, in: frame.links.id)
        guard shown?.id != entry.id, let old: WebURL = frame.url else { return }
        frame.setURL(entry.url)
        frame.historyChanged(from: old)
        if entry.scrollRestoration == .auto { frame.restoreScroll(entry.scroll, or: entry.url.fragment) }
    }
}
