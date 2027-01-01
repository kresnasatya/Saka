// MARK: - BackgroundLayout

struct BackgroundLayout {
    struct Pass {
        let slot: LayoutSlot
        let key: LayoutJobKey
        let movesViewportOnly: Bool
        var isDirty: Bool = false
    }

    private(set) var pass: Pass?

    mutating func start(_ key: LayoutJobKey, movesViewportOnly: Bool) -> LayoutSlot {
        let slot: LayoutSlot = LayoutSlot()
        pass = Pass(slot: slot, key: key, movesViewportOnly: movesViewportOnly)
        return slot
    }

    mutating func noteChange() {
        pass?.isDirty = true
    }

    mutating func finish(_ slot: LayoutSlot) -> Pass? {
        guard let finished: Pass = pass, finished.slot === slot else { return nil }
        pass = nil
        return finished
    }

    mutating func abandon() {
        pass = nil
    }
}
