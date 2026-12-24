// MARK: - InlineBoxEdge

// CSS 2.1 §9.2.1.1 and §8.6: an edge is cut where a block breaks the element, and a cut edge
// has no padding or border.
struct InlineBoxEdge {
    let dom: NodeID
    let side: Side
    let isCut: Bool

    enum Side {
        case start
        case end
    }
}
