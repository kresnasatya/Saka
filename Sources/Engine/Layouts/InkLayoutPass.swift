import Foundation

// MARK: - InkLayoutPass

extension LayoutTree {
    mutating func recordInk(_ id: LayoutID) {
        let own: InkExtent = InkExtent(selfRect(id))
        var ink: InkExtent = own
        if !clipsContent(id) {
            for child in childrenIDs(of: id) {
                ink = ink.union(childInk(child))
            }
        }
        guard self[block: id].paint.ink != ink else { return }
        self[block: id].paint.ink = ink
    }

    private func childInk(_ child: LayoutID) -> InkExtent {
        if isLine(child) { return lineInk(child) }
        guard isBlock(child) else { return InkExtent(selfRect(child)) }
        return self[block: child].paint.ink ?? .unbounded
    }

    func lineInk(_ line: LayoutID) -> InkExtent {
        return inlineBoxes(in: line).reduce(InkExtent(selfRect(line)).union(textInk(line)), { $0.union(childInk($1)) })
    }

    // CSS 2.1 §10.8.1: text taller than its "line-height" reaches out of the line.
    private func textInk(_ line: LayoutID) -> InkExtent {
        let text: InlineExtent = self[line: line].inlineBoxes.text
        guard !text.isNone else { return .none }
        let baseline: CGFloat = y(line) + ascent(line)
        return InkExtent(top: baseline - text.ascent, bottom: baseline + text.descent)
    }

    private func clipsContent(_ id: LayoutID) -> Bool {
        switch domView(id).style.computed.layout.overflow {
        case .hidden, .clip, .scroll:
            return true
        case .visible, .auto, .other:
            return false
        }
    }
}
