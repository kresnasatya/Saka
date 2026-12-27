import Foundation

struct FrameInteractionState {
    var focus: NodeID?
    var pointed: PointedElements
    var scrollFocus: NodeID?
    var needsFocusScroll: Bool

    init() {
        self.focus = nil
        self.pointed = PointedElements()
        self.scrollFocus = nil
        self.needsFocusScroll = false
    }
}
