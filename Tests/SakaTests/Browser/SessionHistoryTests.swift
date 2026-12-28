import Testing

@testable import Engine

@MainActor
struct SessionHistoryTests {
    private let root: FrameID = FrameID(raw: 0)
    private let child: FrameID = FrameID(raw: 1)

    @Test func aReplacedLoadLeavesNoStep() {
        var history: SessionHistory = SessionHistory()
        visit("/a", in: &history)
        history.begin(root, at: WebURL("https://a.example/slow"), payload: nil, by: .user)
        history.begin(root, at: WebURL("https://a.example/b"), payload: nil, by: .user)
        #expect(history.count == 2)
        #expect(history.entry(of: root)?.url.path == "/b")
    }

    @Test func aStepOfARemovedFrameIsSkipped() {
        var history: SessionHistory = SessionHistory()
        visit("/a", in: &history)
        _ = history.commit(child, at: WebURL("https://a.example/inner"), by: .user)
        history.push(child, at: WebURL("https://a.example/inner2"), state: nil)
        visit("/b", in: &history)
        #expect(history.target(by: -1, isLive: { $0 == root }) == 0)
        #expect(history.target(by: -1, isLive: { _ in true }) == 1)
        #expect(history.target(by: -3, isLive: { _ in true }) == nil)
    }

    @Test func goingBackNamesEachChangedFrameOnce() {
        var history: SessionHistory = SessionHistory()
        visit("/a", in: &history)
        _ = history.commit(child, at: WebURL("https://a.example/inner"), by: .user)
        for name: String in ["1", "2"] { history.push(child, at: WebURL("https://a.example/inner" + name), state: name) }
        let changed: [(frame: FrameID, entry: SessionHistoryEntry)] = history.move(to: 0)
        #expect(changed.map(\.frame) == [child])
        #expect(changed.first?.entry.url.path == "/inner")
    }

    @Test func theListHasALimit() {
        var history: SessionHistory = SessionHistory()
        visit("/a", in: &history)
        for number: Int in 0..<(SessionHistory.limit + 50) { history.push(root, at: WebURL("https://a.example/\(number)"), state: nil) }
        #expect(history.count == SessionHistory.limit)
        #expect(history.entry(of: root)?.url.path == "/\(SessionHistory.limit + 49)")
        #expect(history.target(by: 1, isLive: { _ in true }) == nil)
    }

    private func visit(_ path: String, in history: inout SessionHistory) {
        let url: WebURL = WebURL("https://a.example" + path)
        history.begin(root, at: url, payload: nil, by: .user)
        _ = history.commit(root, at: url, by: .user)
    }
}
