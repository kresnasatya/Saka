import Foundation

struct FrameLayoutTree {
    var isDirty: Bool
    var forced: Bool
    var rebuilds: Bool = false
    private(set) var change: LayoutChange

    init() {
        self.isDirty = true
        self.forced = true
        self.change = .content
    }

    mutating func note(_ change: LayoutChange) {
        isDirty = true
        self.change = max(self.change, change)
    }

    mutating func takeChange() -> LayoutChange {
        defer { change = .none }
        return change
    }
}
