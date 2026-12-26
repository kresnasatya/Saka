// MARK: - InlineStyle

// CSSOM §7.1: the declarations of a style attribute.
struct InlineStyle {
    private(set) var normal: [String: String]
    private(set) var important: [String: String]

    init(_ css: String) {
        let parts: (normal: [String: String], important: [String: String]) = CSSParser(css).bodyParts()
        self.normal = parts.normal.filter({ parts.important[$0.key] == nil })
        self.important = parts.important
    }

    var names: [String] {
        return (Array(normal.keys) + Array(important.keys)).sorted()
    }

    // CSSOM §6.6.1 "getPropertyValue()"
    func value(_ name: String) -> String {
        return normal[name] ?? important[name] ?? StyleText.shorthand(name, { normal[$0] ?? important[$0] }) ?? ""
    }

    func isImportant(_ name: String) -> Bool {
        let longhands: [String] = CSSParser.longhandNames(of: name)
        return longhands.isEmpty ? important[name] != nil : longhands.allSatisfy({ important[$0] != nil })
    }

    // CSSOM §6.6.1 "setProperty()": an empty value removes the property, and one that cannot be read changes nothing.
    mutating func set(_ name: String, _ value: String, isImportant: Bool) {
        guard !value.allSatisfy(\.isWhitespace) else { return remove(name) }
        guard !Self.endsDeclaration(value) else { return }
        let parts: (normal: [String: String], important: [String: String]) = CSSParser("\(name): \(value)").bodyParts()
        guard parts.important.isEmpty, !parts.normal.isEmpty else { return }
        remove(name)
        for (longhand, text): (String, String) in parts.normal {
            normal[longhand] = isImportant ? nil : text
            important[longhand] = isImportant ? text : nil
        }
    }

    mutating func remove(_ name: String) {
        for longhand: String in CSSParser.longhandNames(of: name) + [name] {
            normal[longhand] = nil
            important[longhand] = nil
        }
    }

    // CSSOM §6.6 "serialize a CSS declaration block"
    var text: String {
        return names.map({ (name: String) -> String in
            normal[name].map({ "\(name): \($0);" }) ?? "\(name): \(important[name] ?? "") !important;"
        }).joined(separator: " ")
    }

    private static func endsDeclaration(_ value: String) -> Bool {
        var depth: Int = 0
        var quote: Character?
        for character: Character in value {
            if let open: Character = quote {
                if character == open { quote = nil }
                continue
            }
            switch character {
            case "\"", "'": quote = character
            case "(": depth += 1
            case ")": depth -= 1
            case ";", "}", "!": if depth <= 0 { return true }
            default: break
            }
        }
        return false
    }
}
