import Foundation

// MARK: - TableHints

// HTML §15.3.3 and §15.3.8
enum TableHints {
    static func apply(to tag: String) -> Bool {
        switch tag {
        case "table", "td", "th", "tr", "col", "colgroup", "thead", "tbody", "tfoot": return true
        default: return false
        }
    }

    static func declarations(in snapshot: StyleSnapshot, at index: Int, parentAlign: TextAlign?) -> [String: String] {
        let content: StyleContent = snapshot.node(index).content
        guard let tag: String = content.tag else { return [:] }
        var found: [String: String] = [:]
        let attributes: [String: String] = content.attributes
        found["background-color"] = attributes["bgcolor"].flatMap({ color($0) })
        found["width"] = attributes["width"].flatMap({ size($0) })
        if tag != "col", tag != "colgroup" { found["height"] = attributes["height"].flatMap({ size($0) }) }
        let around: TextAlign = parentAlign ?? .start
        if tag == "table" {
            addTable(attributes, around: around, to: &found)
        } else {
            found["vertical-align"] = attributes["valign"]?.lowercased()
            found["text-align"] = PresentationalHints.blockAlignment(attributes["align"])
        }
        // HTML §15.3.8: a header cell is centered unless something around it is aligned, and in quirks mode a table starts anew.
        if tag == "th", found["text-align"] == nil, around == .start { found["text-align"] = TextAlign.center.rawValue }
        if tag == "table", around.movesBlocks || snapshot.isQuirky { found["text-align"] = TextAlign.start.rawValue }
        if tag == "table", snapshot.isQuirky { found["line-height"] = "normal" }
        if tag == "td" || tag == "th" {
            if attributes["nowrap"] != nil { found["white-space"] = "nowrap" }
            addCell(table(around: index, in: snapshot)?.attributes ?? [:], to: &found)
        }
        return found
    }

    private static func addTable(_ attributes: [String: String], around: TextAlign, to found: inout [String: String]) {
        found["border-spacing"] = "\(pixels(attributes["cellspacing"]) ?? 2)px"
        if let width: CGFloat = borderWidth(attributes["border"]) { addBorder("\(width)px", "outset", to: &found) }
        let align: String? = attributes["align"]?.lowercased()
        if align == "left" || align == "right" { found["float"] = align }
        guard align == nil || align == "center" else { return }
        if align == "center" || around == .blocksCenter || around == .blocksRight { found["margin-left"] = "auto" }
        if align == "center" || around == .blocksCenter { found["margin-right"] = "auto" }
    }

    private static func addCell(_ table: [String: String], to found: inout [String: String]) {
        let padding: CGFloat = pixels(table["cellpadding"]) ?? 1
        for side: String in ["top", "right", "bottom", "left"] { found["padding-\(side)"] = "\(padding)px" }
        if let width: CGFloat = borderWidth(table["border"]), width > 0 { addBorder("1px", "inset", to: &found) }
    }

    private static func addBorder(_ width: String, _ style: String, to found: inout [String: String]) {
        for side: String in ["top", "right", "bottom", "left"] {
            found["border-\(side)-width"] = width
            found["border-\(side)-style"] = style
            found["border-\(side)-color"] = "gray"
        }
    }

    // MARK: - Around the element

    private static func table(around cell: Int, in snapshot: StyleSnapshot) -> StyleContent? {
        return sequence(first: cell, next: { snapshot.flatParent(of: $0) }).dropFirst().prefix(3)
            .map({ snapshot.node($0).content }).first(where: { $0.tag == "table" })
    }

    // MARK: - Values

    // HTML §2.3.4.5: zero does not count as a size.
    private static func size(_ text: String) -> String? {
        guard let length: Length = PresentationalHints.dimension(text), length.px > 0 || length.percent > 0 else { return nil }
        return length.percent == 0 ? "\(length.px)px" : "\(length.percent)%"
    }

    private static func pixels(_ text: String?) -> CGFloat? {
        return text.flatMap({ PresentationalHints.dimension($0)?.fixed })
    }

    // HTML §15.3.8: a border attribute that is not a number stands for 1.
    private static func borderWidth(_ text: String?) -> CGFloat? {
        return text.map({ pixels($0) ?? 1 })
    }

    // HTML §2.3.6 "rules for parsing a legacy color value"
    static func color(_ text: String) -> String? {
        let value: String = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !value.isEmpty, value != "transparent" else { return nil }
        if !value.hasPrefix("#"), BrowserColor.parse(value) != nil { return value }
        if value.hasPrefix("#"), value.count == 4, BrowserColor.parse(value) != nil { return value }
        var digits: [Character] = (value.hasPrefix("#") ? value.dropFirst() : value[...]).prefix(128).map({ $0.isASCII && $0.isHexDigit ? $0 : "0" })
        while digits.isEmpty || digits.count % 3 != 0 { digits.append("0") }
        let length: Int = digits.count / 3
        var parts: [ArraySlice<Character>] = (0..<3).map({ digits[($0 * length)..<(($0 + 1) * length)].suffix(8) })
        while parts[0].count > 2, parts.allSatisfy({ $0.first == "0" }) { parts = parts.map({ $0.dropFirst() }) }
        return "#" + parts.map({ (part: ArraySlice<Character>) -> String in
            let shown: String = String(part.prefix(2))
            return shown.count == 1 ? "0" + shown : shown
        }).joined()
    }
}
