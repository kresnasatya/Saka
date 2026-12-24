import Foundation

// MARK: - SVGReference

struct SVGReference {
    let id: String
    let rest: String

    init?(_ value: String) {
        guard value.prefix(4).lowercased() == "url(", let close: String.Index = value.firstIndex(of: ")") else { return nil }
        let quotes: CharacterSet = CharacterSet(charactersIn: "\"'").union(.whitespacesAndNewlines)
        let target: String = value[value.index(value.startIndex, offsetBy: 4)..<close].trimmingCharacters(in: quotes)
        self.id = target.hasPrefix("#") ? String(target.dropFirst()) : ""
        self.rest = String(value[value.index(after: close)...])
    }
}
