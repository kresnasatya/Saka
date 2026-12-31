import Foundation

struct FrameLayoutTree {
    var isDirty: Bool
    var forced: Bool

    init() {
        self.isDirty = true
        self.forced = true
    }
}
