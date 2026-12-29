// MARK: - ListHints

// HTML §15.3.7
enum ListHints {
    static func isList(_ tag: String?) -> Bool {
        return tag == "ul" || tag == "ol" || tag == "menu"
    }

    static func apply(to tag: String) -> Bool {
        return tag == "li" || isList(tag)
    }

    @MainActor
    static func declarations(for node: DOMRef, direction: TextDirection?) -> [String: String] {
        guard let element: ElementRef = node.element else { return [:] }
        let marker: ListStyle.Marker? = marker(element.attributes["type"])
        guard isList(element.tag) else {
            return element.tag == "li" ? marker.map({ ["list-style-type": $0.rawValue] }) ?? [:] : [:]
        }
        let used: TextDirection = direction ?? node.flatParent?.style.computed.text.direction ?? .ltr
        return [
            used == .rtl ? "padding-right" : "padding-left": "40px",
            "list-style-type": (marker ?? (element.tag == "ol" ? .decimal : bullet(for: node))).rawValue,
        ]
    }

    private static func marker(_ type: String?) -> ListStyle.Marker? {
        switch type {
        case "1": return .decimal
        case "a": return .lowerAlpha
        case "A": return .upperAlpha
        case "i": return .lowerRoman
        case "I": return .upperRoman
        case let name?:
            let shape: ListStyle.Marker? = ListStyle.Marker(rawValue: name.lowercased())
            return shape.flatMap({ [.none, .disc, .circle, .square].contains($0) ? $0 : nil })
        case nil: return nil
        }
    }

    @MainActor
    private static func bullet(for node: DOMRef) -> ListStyle.Marker {
        var isInList: Bool = false
        var current: DOMRef? = node.flatParent
        while let outer: DOMRef = current {
            if isList(outer.element?.tag) {
                if isInList { return .square }
                isInList = true
            }
            current = outer.flatParent
        }
        return isInList ? .circle : .disc
    }
}
