import Engine
import CoreText
import Foundation

// MARK: - CTFontProvider

struct CTFontProvider: FontProvider {
    func face(for description: FontDescription) -> any FontFace {
        var traits: CTFontSymbolicTraits = []
        if description.weight == "bold" { traits.insert(.traitBold) }
        if description.style == "italic" { traits.insert(.traitItalic) }

        let size: CGFloat = CGFloat(description.size)
        let base: CTFont = Self.baseFont(family: description.family, size: size)
        return CTFontFace(CTFontCreateCopyWithSymbolicTraits(base, size, nil, traits, traits) ?? base)
    }

    /// CSS Fonts 4 §2.1.5: `system-ui` renders text in the default user interface font.
    /// Every family the engine does not know falls back to the serif face.
    private static func baseFont(family: String, size: CGFloat) -> CTFont {
        switch family {
        case "monospace":
            return CTFontCreateWithName("Courier New" as CFString, size, nil)
        case "system-ui":
            if let interface: CTFont = CTFontCreateUIFontForLanguage(.system, size, nil) {
                return interface
            }
        default:
            break
        }
        return CTFontCreateWithName("Georgia" as CFString, size, nil)
    }
}
