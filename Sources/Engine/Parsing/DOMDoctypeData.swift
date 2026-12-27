// MARK: - DOMDoctypeData

// DOM §4.6
struct DOMDoctypeData: Equatable {
    var name: String
    var publicID: String
    var systemID: String
}

extension DOMDoctypeData {
    // HTML §13.2.5.53 to §13.2.5.67: a name, then PUBLIC with one or two quoted texts, or SYSTEM with one.
    init(markup: String) {
        var rest: Substring = markup.dropFirst("!doctype".count).drop(while: { $0.isWhitespace })
        let name: Substring = rest.prefix(while: { !$0.isWhitespace })
        rest = rest.dropFirst(name.count).drop(while: { $0.isWhitespace })
        let keyword: String = rest.prefix("public".count).lowercased()
        rest = rest.dropFirst("public".count)
        let first: String? = Self.quoted(&rest)
        let second: String? = Self.quoted(&rest)
        self.name = name.lowercased()
        self.publicID = keyword == "public" ? first ?? "" : ""
        self.systemID = (keyword == "public" ? second : keyword == "system" ? first : nil) ?? ""
    }

    private static func quoted(_ rest: inout Substring) -> String? {
        rest = rest.drop(while: { $0.isWhitespace })
        guard let quote: Character = rest.first, quote == "\"" || quote == "'" else { return nil }
        let text: Substring = rest.dropFirst().prefix(while: { $0 != quote })
        rest = rest.dropFirst(text.count + 2)
        return String(text)
    }
}
