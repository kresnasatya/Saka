// MARK: - BackgroundLayout

struct BackgroundLayout {
    struct Pass {
        let id: UInt
        let key: LayoutJobKey
        let movesViewportOnly: Bool
        var isDirty: Bool = false
    }

    private(set) var pass: Pass?
    private var lastID: UInt = 0

    mutating func start(_ key: LayoutJobKey, movesViewportOnly: Bool) -> UInt {
        lastID &+= 1
        pass = Pass(id: lastID, key: key, movesViewportOnly: movesViewportOnly)
        return lastID
    }

    mutating func noteChange() {
        pass?.isDirty = true
    }

    mutating func finish(_ id: UInt) -> Pass? {
        guard let finished: Pass = pass, finished.id == id else { return nil }
        pass = nil
        return finished
    }

    mutating func abandon() {
        pass = nil
    }
}
