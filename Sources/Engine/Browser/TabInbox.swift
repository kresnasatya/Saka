// MARK: - TabInbox

struct TabInbox {
    var lastSequence: UInt64 = 0
    private var waiting: [Int: () -> Void] = [:]
    private var lastToken: Int = 0

    mutating func waitForKey(_ unused: (() -> Void)?) -> Int {
        lastToken += 1
        if let unused { waiting[lastToken] = unused }
        return lastToken
    }

    mutating func answerKey(_ token: Int, used: Bool) {
        guard let unused: () -> Void = waiting.removeValue(forKey: token) else { return }
        if !used { unused() }
    }
}
