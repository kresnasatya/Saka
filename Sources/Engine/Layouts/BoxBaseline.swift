import Foundation

// MARK: - BoxBaseline

extension LayoutTree {
    // CSS 2.1 §10.8.1: the baseline of an inline-block is that of its last line box in the normal flow.
    func lastBaseline(of box: LayoutID) -> CGFloat? {
        switch domView(box).style.computed.layout.overflow {
        case .visible, .clip: break
        default: return nil
        }
        var pending: [LayoutID] = childrenIDs(of: box)
        while let id: LayoutID = pending.popLast() {
            if isLine(id) {
                if !childrenIDs(of: id).isEmpty || !self[line: id].content.boxes.isEmpty { return y(id) + ascent(id) }
            } else if isBlock(id), !isOutOfFlow(id), blockFloating(id).side == .none {
                pending.append(contentsOf: childrenIDs(of: id))
            }
        }
        return nil
    }
}
