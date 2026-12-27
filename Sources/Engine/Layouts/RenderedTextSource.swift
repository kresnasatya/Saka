// MARK: - RenderedTextSource

// CSS Text 3 §4.1.1: white space can collapse, so a shown character is not at the same place as in the text it comes from.
struct RenderedTextSource {
    private let characters: [Character]
    private var index: Int = 0
    private var offset: Int = 0

    init(_ text: String) {
        self.characters = Array(text)
    }

    // The place of each shown character in the text, in UTF-16 units.
    mutating func places(of shown: String) -> [Range<Int>] {
        return shown.map({ place(of: $0) })
    }

    private mutating func place(of shown: Character) -> Range<Int> {
        if !shown.isWhitespace { skipHidden() }
        guard index < characters.count, shown.isWhitespace == characters[index].isWhitespace, shown != "-" || characters[index] == "-" else { return offset..<offset }
        let start: Int = offset
        advance()
        return start..<offset
    }

    private mutating func skipHidden() {
        while index < characters.count, characters[index].isWhitespace || characters[index] == "\u{AD}" { advance() }
    }

    private mutating func advance() {
        offset += characters[index].utf16.count
        index += 1
    }
}
