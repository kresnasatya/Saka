// MARK: - BackgroundLayout

struct BackgroundLayout {
    struct Pass {
        let slot: LayoutSlot
        let key: LayoutJobKey
        let holdsPaint: Bool
        var change: LayoutChange = .none
    }

    private(set) var pass: Pass?

    mutating func start(_ key: LayoutJobKey, holdsPaint: Bool) -> LayoutSlot {
        let slot: LayoutSlot = LayoutSlot()
        pass = Pass(slot: slot, key: key, holdsPaint: holdsPaint)
        return slot
    }

    mutating func note(_ change: LayoutChange) {
        guard let current: LayoutChange = pass?.change else { return }
        pass?.change = max(current, change)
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
