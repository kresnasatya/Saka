// MARK: - ListHints

// HTML §15.3.7
enum ListHints {
    static func isList(_ tag: String?) -> Bool {
        return tag == "ul" || tag == "ol" || tag == "menu"
    }

    static func apply(to tag: String) -> Bool {
        return tag == "li" || isList(tag)
    }

    static func declarations(
        in snapshot: StyleSnapshot,
        at index: Int,
        direction: TextDirection?,
        parentDirection: TextDirection?
    ) -> [String: String] {
        let content: StyleContent = snapshot.node(index).content
        guard let tag: String = content.tag else { return [:] }
        let marker: ListStyle.Marker? = marker(content.attributes["type"])
        guard isList(tag) else {
            return tag == "li" ? marker.map({ ["list-style-type": $0.rawValue] }) ?? [:] : [:]
        }
        let used: TextDirection = direction ?? parentDirection ?? .ltr
        return [
            used == .rtl ? "padding-right" : "padding-left": "40px",
            "list-style-type": (marker ?? (tag == "ol" ? .decimal : bullet(in: snapshot, at: index))).rawValue,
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

    private static func bullet(in snapshot: StyleSnapshot, at index: Int) -> ListStyle.Marker {
        var isInList: Bool = false
        var current: Int? = snapshot.flatParent(of: index)
        while let outer: Int = current {
            if isList(snapshot.node(outer).content.tag) {
                if isInList { return .square }
                isInList = true
            }
            current = snapshot.flatParent(of: outer)
        }
        return isInList ? .circle : .disc
    }
}
