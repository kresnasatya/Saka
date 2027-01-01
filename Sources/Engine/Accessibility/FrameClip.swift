import Foundation

// MARK: - FrameClip

// An iframe shows a part of its page: the page is moved by the scroll, inside the border.
struct FrameClip: Sendable {
    let scroll: CGFloat
    let border: CGFloat
}
