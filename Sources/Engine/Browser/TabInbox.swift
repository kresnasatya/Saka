// MARK: - TabInbox

struct TabInbox {
    var lastSequence: UInt64 = 0
    private var waiting: [Int: (TabAnswer) -> Void] = [:]
    private var lastToken: Int = 0

    mutating func wait(_ handler: @escaping (TabAnswer) -> Void) -> Int {
        lastToken += 1
        waiting[lastToken] = handler
        return lastToken
    }

    mutating func answer(_ token: Int, _ answer: TabAnswer) -> ((TabAnswer) -> Void)? {
        return waiting.removeValue(forKey: token)
    }
}
