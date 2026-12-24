import Foundation

// MARK: - SupportsCondition

struct SupportsCondition {
    private static let deepestNesting: Int = 32

    private let chars: [Character]
    private let depth: Int
    private var index: Int = 0

    static func evaluate(_ text: String) -> Bool? {
        var condition: SupportsCondition = SupportsCondition(chars: Array(text), depth: 0)
        return condition.whole()
    }

    private init(chars: [Character], depth: Int) {
        self.chars = chars
        self.depth = depth
    }

    // MARK: - Grammar

    // CSS Conditional 3 §6: "not" takes one operand, and "and" and "or" do not mix without
    // parentheses. Anything else is invalid.
    private mutating func whole() -> Bool? {
        skipWhitespace()
        if takeKeyword("not") {
            guard let operand: Bool = operand(), isAtEnd else { return nil }
            return !operand
        }
        guard var result: Bool = operand() else { return nil }
        guard !isAtEnd else { return result }
        let isAnd: Bool = takeKeyword("and")
        guard isAnd || takeKeyword("or") else { return nil }
        repeat {
            guard let next: Bool = operand() else { return nil }
            result = isAnd ? result && next : result || next
        } while takeKeyword(isAnd ? "and" : "or")
        return isAtEnd ? result : nil
    }

    private mutating func operand() -> Bool? {
        let start: Int = index
        while index < chars.count, Self.isNameCharacter(chars[index]) { index += 1 }
        let isFunction: Bool = index > start
        guard let inner: [Character] = parenthesized() else { return nil }
        skipWhitespace()
        // CSS Conditional 3 §6: whatever else fits in parentheses or a function is false.
        guard !isFunction, depth < Self.deepestNesting else { return false }
        if let declaration: (name: String, value: String) = Self.declaration(inner) {
            return DeclarationSupport.supports(declaration.name, declaration.value)
        }
        var nested: SupportsCondition = SupportsCondition(chars: inner, depth: depth + 1)
        return nested.whole() ?? false
    }

    private static func declaration(_ chars: [Character]) -> (name: String, value: String)? {
        let trimmed: ArraySlice<Character> = chars.drop(while: { $0.isWhitespace })
        let name: ArraySlice<Character> = trimmed.prefix(while: isNameCharacter)
        let rest: ArraySlice<Character> = trimmed.dropFirst(name.count).drop(while: { $0.isWhitespace })
        guard !name.isEmpty, rest.first == ":" else { return nil }
        var value: String = String(rest.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        if let bang: String.Index = value.lastIndex(of: "!"),
            value[value.index(after: bang)...].trimmingCharacters(in: .whitespaces).lowercased() == "important"
        {
            value = value[..<bang].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (String(name), value)
    }

    // MARK: - Tokens

    private var isAtEnd: Bool { index == chars.count }

    private mutating func skipWhitespace() {
        while index < chars.count, chars[index].isWhitespace { index += 1 }
    }

    private mutating func takeKeyword(_ keyword: String) -> Bool {
        let end: Int = index + keyword.count
        guard end < chars.count, chars[end].isWhitespace, String(chars[index..<end]).lowercased() == keyword else { return false }
        index = end
        skipWhitespace()
        return true
    }

    private mutating func parenthesized() -> [Character]? {
        guard index < chars.count, chars[index] == "(" else { return nil }
        let start: Int = index + 1
        var level: Int = 0
        var quote: Character? = nil
        while index < chars.count {
            let c: Character = chars[index]
            index += 1
            if c == "\\" {
                index = min(index + 1, chars.count)
            } else if let open: Character = quote {
                if c == open { quote = nil }
            } else if c == "\"" || c == "'" {
                quote = c
            } else if c == "(" {
                level += 1
            } else if c == ")" {
                level -= 1
                if level == 0 { return Array(chars[start..<(index - 1)]) }
            }
        }
        return nil
    }

    private static func isNameCharacter(_ c: Character) -> Bool {
        return c.isLetter || c.isNumber || c == "-" || c == "_"
    }
}
