import Foundation

enum LayoutEffect: Sendable {
    case iframeViewport(node: NodeID, width: CGFloat, height: CGFloat)
}
