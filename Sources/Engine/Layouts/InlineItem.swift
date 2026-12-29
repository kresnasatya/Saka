enum InlineItem {
    case text(InlineTextItem)
    case embed(LayoutElementView, InlineSpacing)
    case box(LayoutElementView, InlineSpacing)
    /// CSS 2.1 §9.5: a float inside inline content is placed while its lines
    /// are broken, at the top of the line it appears on.
    case float(LayoutElementView)
    // CSS 2.1 §9.6: an absolutely positioned box takes no room in the line it appears on.
    case absolute(LayoutElementView)
    case boxEdge(InlineBoxEdge)
    case lineBreak(NodeID)

    var isOutOfFlow: Bool {
        switch self {
        case .float, .absolute: return true
        case .text, .embed, .box, .boxEdge, .lineBreak: return false
        }
    }
}
