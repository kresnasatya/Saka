import Foundation

struct FrameLinks {
    weak var tab: TabContent?
    let id: FrameID
    let parent: FrameID?
    let element: NodeID?
}
