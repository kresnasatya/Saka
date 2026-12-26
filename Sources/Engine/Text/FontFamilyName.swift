// MARK: - FontFamilyName

package struct FontFamilyName: Equatable {
    package let text: String
    package let isQuoted: Bool

    // CSS Fonts 4 §2.1.1: names are separated by commas, and the words of a name without quotes
    // are joined by single spaces.
    package static func list(_ css: String) -> [FontFamilyName] {
        var names: [FontFamilyName] = []
        var rest: Substring = css[...]
        while let start: Substring.Index = rest.firstIndex(where: { !$0.isWhitespace && $0 != "," }) {
            rest = rest[start...]
            let first: Character = rest[start]
            if first == "\"" || first == "'" {
                rest = rest.dropFirst()
                let end: Substring.Index = rest.firstIndex(of: first) ?? rest.endIndex
                names.append(FontFamilyName(text: String(rest[..<end]), isQuoted: true))
                rest = rest[end...].drop(while: { $0 != "," })
            } else {
                let end: Substring.Index = rest.firstIndex(of: ",") ?? rest.endIndex
                let words: [Substring] = rest[..<end].split(whereSeparator: { $0.isWhitespace })
                names.append(FontFamilyName(text: words.joined(separator: " "), isQuoted: false))
                rest = rest[end...]
            }
        }
        return names
    }
}
