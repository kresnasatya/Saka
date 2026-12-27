import Foundation

// MARK: - CanvasFont

// CSS Fonts 4 §2.7 and HTML §4.12.5.1.5 "font": the text is the serialized form of what was understood.
struct CanvasFont {
    let text: String
    let font: BrowserFont

    static let standard: CanvasFont = CanvasFont(size: 10, family: "sans-serif", traits: Traits())

    private struct Traits {
        var style: String = "normal"
        var variant: String = "normal"
        var weight: Int = 400
    }

    private init(size: CGFloat, family: String, traits: Traits) {
        let weight: String? = traits.weight == 400 ? nil : traits.weight == 700 ? "bold" : String(traits.weight)
        let shownSize: String = size == size.rounded() ? String(Int(size)) : String(Double(size))
        self.text = [traits.style == "normal" ? nil : traits.style, traits.variant == "normal" ? nil : traits.variant, weight, "\(shownSize)px", family].compactMap({ $0 }).joined(separator: " ")
        self.font = getFont(size: max(1, Int(size.rounded())), weight: traits.weight >= 600 ? "bold" : "normal", style: traits.style == "normal" ? "roman" : "italic", family: family)
    }

    init?(_ css: String, surroundingSize: CGFloat) {
        guard !css.contains(where: { ";{}!".contains($0) }) else { return nil }
        var words: [Substring] = css.split(whereSeparator: { $0.isWhitespace })
        var traits: Traits = Traits()
        while let word: Substring = words.first, Self.read(word.lowercased(), into: &traits) { words.removeFirst() }

        guard let sizeWord: Substring = words.first else { return nil }
        words.removeFirst()
        let parts: [Substring] = sizeWord.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard let size: CGFloat = Self.size(parts[0].lowercased(), surroundingSize: surroundingSize) else { return nil }
        if parts.count == 2, parts[1].isEmpty { words = Array(words.dropFirst()) }
        if parts.count == 1, let next: Substring = words.first, next.hasPrefix("/") { words = Array(words.dropFirst(next == "/" ? 2 : 1)) }

        let family: String = words.joined(separator: " ").replacingOccurrences(of: "'", with: "\"")
        guard !family.isEmpty, !family.hasPrefix(","), !family.hasSuffix(",") else { return nil }
        self.init(size: size, family: family, traits: traits)
    }

    private static func read(_ word: String, into traits: inout Traits) -> Bool {
        switch word {
        case "normal", "ultra-condensed", "extra-condensed", "condensed", "semi-condensed", "semi-expanded", "expanded", "extra-expanded", "ultra-expanded": break
        case "italic", "oblique": traits.style = word
        case "small-caps": traits.variant = word
        case "bold", "bolder": traits.weight = 700
        case "lighter": traits.weight = 100
        default:
            guard let weight: Int = Int(word), (1...1000).contains(weight) else { return false }
            traits.weight = weight
        }
        return true
    }

    // CSS Values 4 §6.1 and §6.2
    private static func size(_ word: String, surroundingSize: CGFloat) -> CGFloat? {
        let units: [(name: String, size: CGFloat)] = [
            ("px", 1), ("pt", 4 / 3), ("pc", 16), ("in", 96), ("cm", 96 / 2.54), ("mm", 96 / 25.4), ("rem", 16), ("em", surroundingSize), ("ex", surroundingSize / 2), ("%", surroundingSize / 100),
        ]
        guard let unit: (name: String, size: CGFloat) = units.first(where: { word.hasSuffix($0.name) }), let number: Double = Double(word.dropLast(unit.name.count)), number.isFinite, number >= 0 else { return nil }
        return CGFloat(number) * unit.size
    }
}
