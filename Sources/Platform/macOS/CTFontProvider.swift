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

    // CSS Fonts 4 §2.1: families are tried in the order of the list, and one that is not available
    // is skipped. Saka ends every list with its serif face.
    private static func baseFont(family: String, size: CGFloat) -> CTFont {
        for name: FontFamilyName in FontFamilyName.list(family) {
            if let font: CTFont = (name.isQuoted ? nil : genericFont(name.text.lowercased(), size: size)) ?? installedFont(name.text, size: size) {
                return font
            }
        }
        return CTFontCreateWithName("Georgia" as CFString, size, nil)
    }

    // CSS Fonts 4 §2.1.5: `system-ui` renders text in the default user interface font.
    private static func genericFont(_ keyword: String, size: CGFloat) -> CTFont? {
        switch keyword {
        case "serif": return CTFontCreateWithName("Georgia" as CFString, size, nil)
        case "sans-serif": return CTFontCreateWithName("Helvetica" as CFString, size, nil)
        case "monospace": return CTFontCreateWithName("Courier New" as CFString, size, nil)
        case "system-ui": return CTFontCreateUIFontForLanguage(.system, size, nil)
        default: return nil
        }
    }

    // CSS Fonts 4 §5.1: family names are matched without regard to case.
    private static func installedFont(_ family: String, size: CGFloat) -> CTFont? {
        let wanted: CTFontDescriptor = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
        let required: CFSet = [kCTFontFamilyNameAttribute] as NSSet
        guard let found: CTFontDescriptor = CTFontDescriptorCreateMatchingFontDescriptor(wanted, required) else { return nil }
        return CTFontCreateWithFontDescriptor(found, size, nil)
    }
}
