// MARK: - PointerEvents

// CSS UI 4 §6.2 and SVG 2 §15.6: the other values choose parts of a shape, which Saka does not
// draw as boxes, so they count as auto.
enum PointerEvents: String {
    case auto
    case none

    private init?(css: String) {
        switch css.lowercased() {
        case "none": self = .none
        case "inherit", "unset": return nil
        case "auto", "initial", "visiblepainted", "visiblefill", "visiblestroke", "visible", "painted", "fill", "stroke", "bounding-box", "all": self = .auto
        default: return nil
        }
    }

    // CSS UI 4 §6.2: inherited, with the initial value auto.
    static func used(by node: NodeID, in dom: DOMTree) -> PointerEvents {
        return used(along: sequence(first: node, next: { dom.flatParent(of: $0) }), declared: { dom[style: $0].unknownValue("pointer-events") })
    }

    static func used(along chain: some Sequence<NodeID>, declared: (NodeID) -> String?) -> PointerEvents {
        for id: NodeID in chain {
            if let raw: String = declared(id), let value: PointerEvents = PointerEvents(css: raw) { return value }
        }
        return .auto
    }
}
