import Foundation

// MARK: - RenderPasses

struct RenderPasses {
    struct Pass {
        let slot: RenderSlot
        let key: LayoutJobKey
        let note: RenderNote
        var change: LayoutChange = .none
    }

    private(set) var pass: Pass?

    mutating func start(_ key: LayoutJobKey, note: RenderNote) -> RenderSlot {
        let slot: RenderSlot = RenderSlot()
        pass = Pass(slot: slot, key: key, note: note)
        return slot
    }

    mutating func note(_ change: LayoutChange) {
        guard let current: LayoutChange = pass?.change else { return }
        pass?.change = max(current, change)
    }

    mutating func finish(_ slot: RenderSlot) -> Pass? {
        guard let finished: Pass = pass, finished.slot === slot else { return nil }
        pass = nil
        return finished
    }

    mutating func abandon() {
        pass = nil
    }
}

// MARK: - RenderNote

struct RenderNote {
    let holdsPaint: Bool
    let flipped: Int
    let viewportStyle: Bool
    let time: TimeInterval
}
