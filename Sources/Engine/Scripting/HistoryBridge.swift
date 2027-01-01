// MARK: - HistoryBridge

final class HistoryBridge {
    private let frame: @MainActor () -> Frame?

    init(frame: @escaping @MainActor () -> Frame?) {
        self.frame = frame
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("_updateHistory", {
            [frame] (address: String, state: String, isPush: Bool) -> Bool in
            MainActor.assumeIsolated({ frame()?.updateHistory(to: address, state: state, isPush: isPush) ?? false })
        })

        functions.define("_historyState", {
            [frame] () -> String? in
            MainActor.assumeIsolated({ Self.entry(of: frame())?.state })
        })

        functions.define("_historyLength", {
            [frame] () -> Int in
            MainActor.assumeIsolated({ frame()?.tab?.historyLength ?? 0 })
        })

        functions.define("_scrollRestoration", {
            [frame] () -> String in
            MainActor.assumeIsolated({ (Self.entry(of: frame())?.scrollRestoration ?? .auto).rawValue })
        })

        functions.define("_setScrollRestoration", {
            [frame] (name: String) -> Void in
            MainActor.assumeIsolated({
                guard let mode: ScrollRestoration = ScrollRestoration(rawValue: name), let frame: Frame = frame() else { return }
                frame.tab?.history.change(frame.links.id, { $0.scrollRestoration = mode })
            })
        })

        // HTML §7.4.3: a script asks, and the move happens after it.
        functions.define("_travel", {
            [frame] (delta: Int) -> Void in
            MainActor.assumeIsolated({
                guard let frame: Frame = frame(), let tab: TabContent = frame.tab else { return }
                guard delta != 0 else { return tab.reload(frame) }
                frame.js.schedule("history", { [weak tab] in MainActor.assumeIsolated({ tab?.travel(by: delta) }) })
            })
        })
    }

    @MainActor
    private static func entry(of frame: Frame?) -> SessionHistoryEntry? {
        return frame.flatMap({ $0.tab?.history.shown(in: $0.links.id) })
    }
}
