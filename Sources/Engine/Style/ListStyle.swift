import Foundation

// MARK: - ListStyle

// CSS Lists 3 §3.4 and §3.5
struct ListStyle: Hashable {
    var marker: Marker
    var position: Position

    static let initial: ListStyle = ListStyle(marker: .disc, position: .outside)

    enum Position: String {
        case outside
        case inside
    }
}

// MARK: - Marker

extension ListStyle {
    // CSS Counter Styles 3 §6
    enum Marker: String {
        case none
        case disc
        case circle
        case square
        case decimal
        case decimalLeadingZero = "decimal-leading-zero"
        case lowerAlpha = "lower-alpha"
        case upperAlpha = "upper-alpha"
        case lowerLatin = "lower-latin"
        case upperLatin = "upper-latin"
        case lowerRoman = "lower-roman"
        case upperRoman = "upper-roman"

        func text(for number: Int) -> String? {
            switch self {
            case .none, .disc, .circle, .square: return nil
            case .decimal: return String(number)
            case .decimalLeadingZero: return abs(number) < 10 ? "\(number < 0 ? "-" : "")0\(abs(number))" : String(number)
            case .lowerAlpha, .lowerLatin: return Self.letters(number)?.lowercased() ?? String(number)
            case .upperAlpha, .upperLatin: return Self.letters(number) ?? String(number)
            case .lowerRoman: return Self.roman(number)?.lowercased() ?? String(number)
            case .upperRoman: return Self.roman(number) ?? String(number)
            }
        }

        // CSS Counter Styles 3 §3.1.4: an alphabet counts from 1.
        private static func letters(_ number: Int) -> String? {
            guard number > 0 else { return nil }
            var rest: Int = number
            var found: [UInt8] = []
            while rest > 0 {
                rest -= 1
                found.append(UInt8(ascii: "A") + UInt8(rest % 26))
                rest /= 26
            }
            return String(decoding: found.reversed(), as: UTF8.self)
        }

        private static let romanParts: [(size: Int, text: String)] = [
            (1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"), (50, "L"), (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I"),
        ]

        // CSS Counter Styles 3 §6.1: Roman numbers go from 1 to 3999.
        private static func roman(_ number: Int) -> String? {
            guard (1...3999).contains(number) else { return nil }
            var rest: Int = number
            var text: String = ""
            for part: (size: Int, text: String) in romanParts {
                while rest >= part.size {
                    text += part.text
                    rest -= part.size
                }
            }
            return text
        }
    }
}
