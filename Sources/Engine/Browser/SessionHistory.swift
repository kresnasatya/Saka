// MARK: - SessionHistory

// HTML §7.4.1: one list of steps for all frames of a tab. A step changes one frame, and entries with
// the same document number are one page, also when their addresses differ.
struct SessionHistory {
    static let limit: Int = 512

    private var steps: [(frame: FrameID, entry: SessionHistoryEntry)] = []
    private var index: Int = -1
    private var frames: [FrameID: FrameHistory] = [:]
    private var lastID: Int = 0

    var count: Int { steps.count }

    // MARK: - Reads

    func entry(of frame: FrameID) -> SessionHistoryEntry? {
        return entry(of: frame, at: index)
    }

    func shown(in frame: FrameID) -> SessionHistoryEntry? {
        return frames[frame]?.shown
    }

    func liveCount(isLive: (FrameID) -> Bool) -> Int {
        return max(1, steps.count(where: { isLive($0.frame) }))
    }

    func target(by delta: Int, isLive: (FrameID) -> Bool) -> Int? {
        var left: Int = abs(delta)
        var position: Int = index
        while left > 0 {
            position += delta.signum()
            guard steps.indices.contains(position) else { return nil }
            if isLive(steps[position].frame) { left -= 1 }
        }
        return position
    }

    private func entry(of frame: FrameID, at index: Int) -> SessionHistoryEntry? {
        return steps.prefix(index + 1).last(where: { $0.frame == frame })?.entry ?? frames[frame]?.first
    }

    // MARK: - Window names

    func windowName(of frame: FrameID) -> String {
        return frames[frame]?.windowName ?? ""
    }

    mutating func setWindowName(_ name: String, of frame: FrameID) {
        frames[frame, default: FrameHistory()].windowName = name
    }

    // MARK: - Loads

    mutating func begin(_ frame: FrameID, at url: WebURL, payload: String?, by initiator: RequestInitiator) {
        dropWaitingStep(of: frame)
        let entry: SessionHistoryEntry = makeEntry(at: url, payload: payload, by: initiator)
        steps.removeSubrange((index + 1)...)
        append(frame, entry, at: steps.count)
        frames[frame, default: FrameHistory()].waiting = (entry, true)
    }

    // HTML §7.4.2.2 "navigate" with history handling "replace"
    mutating func beginReplacing(_ frame: FrameID, with url: WebURL, by initiator: RequestInitiator) {
        dropWaitingStep(of: frame)
        let entry: SessionHistoryEntry = makeEntry(at: url, by: initiator)
        if let position: Int = steps.prefix(index + 1).lastIndex(where: { $0.frame == frame }) {
            steps[position].entry = entry
        } else {
            frames[frame, default: FrameHistory()].first = entry
        }
        frames[frame, default: FrameHistory()].waiting = (entry, false)
    }

    mutating func beginAgain(_ frame: FrameID, _ entry: SessionHistoryEntry) {
        frames[frame, default: FrameHistory()].waiting = (entry, false)
    }

    mutating func dropLoad(of frame: FrameID) {
        dropWaitingStep(of: frame)
        frames[frame]?.waiting = nil
    }

    mutating func show(_ entry: SessionHistoryEntry, in frame: FrameID) {
        frames[frame, default: FrameHistory()].waiting = nil
        frames[frame]?.shown = entry
    }

    mutating func commit(_ frame: FrameID, at url: WebURL, by initiator: RequestInitiator) -> SessionHistoryEntry {
        var entry: SessionHistoryEntry = frames[frame]?.waiting?.entry ?? makeEntry(at: url, by: initiator)
        entry.url = url
        if frames[frame]?.waiting == nil { frames[frame, default: FrameHistory()].first = entry }
        frames[frame, default: FrameHistory()].waiting = nil
        store(entry, in: frame)
        return entry
    }

    // MARK: - Same page

    // HTML §7.4.4 "URL and history update steps". A page that is still loading stays the last step.
    mutating func push(_ frame: FrameID, at url: WebURL, state: String?) {
        let old: SessionHistoryEntry = shown(in: frame) ?? commit(frame, at: url, by: .page(nil))
        lastID += 1
        let entry: SessionHistoryEntry = SessionHistoryEntry(
            id: lastID, document: old.document, initiator: old.initiator, url: url, payload: old.payload, state: state, scrollRestoration: old.scrollRestoration
        )
        if frames[frame]?.waiting?.isNew == true, let position: Int = steps.lastIndex(where: { $0.entry.id == frames[frame]?.waiting?.entry.id }) {
            append(frame, entry, at: position)
        } else {
            steps.removeSubrange((index + 1)...)
            append(frame, entry, at: steps.count)
        }
        frames[frame]?.shown = entry
    }

    mutating func change(_ frame: FrameID, _ body: (inout SessionHistoryEntry) -> Void) {
        guard var entry: SessionHistoryEntry = shown(in: frame) else { return }
        body(&entry)
        store(entry, in: frame)
    }

    // MARK: - Moving

    // HTML §7.4.6.1 "apply the history step"
    mutating func move(to target: Int) -> [(frame: FrameID, entry: SessionHistoryEntry)] {
        let passed: ClosedRange<Int> = (min(index, target) + 1)...max(index, target)
        index = target
        var seen: Set<FrameID> = []
        return passed.compactMap({ (position: Int) -> (frame: FrameID, entry: SessionHistoryEntry)? in
            let frame: FrameID = steps[position].frame
            guard seen.insert(frame).inserted else { return nil }
            return entry(of: frame).map({ (frame, $0) })
        })
    }

    // MARK: - Helpers

    private mutating func makeEntry(at url: WebURL, payload: String? = nil, by initiator: RequestInitiator) -> SessionHistoryEntry {
        lastID += 1
        return SessionHistoryEntry(id: lastID, document: lastID, initiator: initiator, url: url, payload: payload)
    }

    private mutating func append(_ frame: FrameID, _ entry: SessionHistoryEntry, at position: Int) {
        steps.insert((frame, entry), at: position)
        index = steps.count - 1
        guard steps.count > Self.limit else { return }
        let gone: (frame: FrameID, entry: SessionHistoryEntry) = steps.removeFirst()
        frames[gone.frame, default: FrameHistory()].first = gone.entry
        index -= 1
    }

    private mutating func dropWaitingStep(of frame: FrameID) {
        guard let waiting: (entry: SessionHistoryEntry, isNew: Bool) = frames[frame]?.waiting, waiting.isNew,
            let position: Int = steps.lastIndex(where: { $0.entry.id == waiting.entry.id })
        else { return }
        steps.remove(at: position)
        if position <= index { index -= 1 }
        frames[frame]?.waiting = nil
    }

    private mutating func store(_ entry: SessionHistoryEntry, in frame: FrameID) {
        frames[frame, default: FrameHistory()].shown = entry
        if frames[frame]?.first?.id == entry.id { frames[frame]?.first = entry }
        if let position: Int = steps.firstIndex(where: { $0.entry.id == entry.id }) { steps[position].entry = entry }
    }
}

// MARK: - FrameHistory

private struct FrameHistory {
    var first: SessionHistoryEntry? = nil
    var shown: SessionHistoryEntry? = nil
    var waiting: (entry: SessionHistoryEntry, isNew: Bool)? = nil
    var windowName: String = ""
}
