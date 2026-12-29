// MARK: - ListDeclaration

// CSS Lists 3 §3.3 to §3.6
enum ListDeclaration {
    static let shorthand: String = "list-style"
    static let longhandNames: [String] = ["list-style-position", "list-style-type"]
    static let names: Set<String> = Set(longhandNames + [shorthand])

    static func longhands(of name: String, value raw: String) -> [String: String]? {
        let value: String = GridValueScanner.normalized(raw)
        let targets: [String] = name == shorthand ? longhandNames : [name]
        if WideKeyword(value) != nil {
            return Dictionary(uniqueKeysWithValues: targets.map({ ($0, value) }))
        }
        switch name {
        case "list-style-type": return ListStyle.Marker(rawValue: value) == nil ? nil : [name: value]
        case "list-style-position": return ListStyle.Position(rawValue: value) == nil ? nil : [name: value]
        default: return GridValueScanner.components(value).flatMap({ expanded($0) })
        }
    }

    // CSS Conditional 3 §6.1: Saka draws no images as markers, and puts every marker outside.
    static func supports(_ name: String, _ value: String) -> Bool {
        guard let found: [String: String] = longhands(of: name, value: value) else { return false }
        return found["list-style-position"] != ListStyle.Position.inside.rawValue && !value.lowercased().contains("url(")
    }

    // CSS Lists 3 §3.6: "none" goes to the image or the type, whichever is not written.
    private static func expanded(_ parts: [String]) -> [String: String]? {
        var position: String?
        var type: String?
        var hasImage: Bool = false
        var noneCount: Int = 0
        for part: String in parts {
            if part == "none" {
                noneCount += 1
            } else if part.hasPrefix("url("), !hasImage {
                hasImage = true
            } else if ListStyle.Position(rawValue: part) != nil, position == nil {
                position = part
            } else if ListStyle.Marker(rawValue: part) != nil, type == nil {
                type = part
            } else {
                return nil
            }
        }
        let open: Int = (hasImage ? 0 : 1) + (type == nil ? 1 : 0)
        guard !parts.isEmpty, noneCount <= open else { return nil }
        let initial: ListStyle = .initial
        return [
            "list-style-position": position ?? initial.position.rawValue,
            "list-style-type": type ?? (noneCount > 0 ? "none" : initial.marker.rawValue),
        ]
    }
}
