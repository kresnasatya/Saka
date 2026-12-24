import Foundation

// MARK: - ConditionOperator

enum ConditionOperator {
    case not
    case all
    case any
}

// MARK: - ConditionScanner

struct ConditionScanner {
    private static let deepestNesting: Int = 32

    let chars: [Character]
    private let depth: Int
    private var index: Int = 0

    init(_ chars: [Character]) {
        self.init(chars: chars, depth: 0)
    }

    private init(chars: [Character], depth: Int) {
        self.chars = chars
        self.depth = depth
    }

    var isAtEnd: Bool { index == chars.count }

    // MARK: - Conditions

    // Media Queries 4 §3 and CSS Conditional 3 §6 share this grammar: "not" takes one
    // operand, and "and" and "or" do not mix without parentheses.
    mutating func condition<Node>(
        allowsOr: Bool = true,
        operand: (inout ConditionScanner) -> Node?,
        combine: (ConditionOperator, [Node]) -> Node
    ) -> Node? {
        skipWhitespace()
        if takeKeyword("not") {
            return operand(&self).map({ combine(.not, [$0]) })
        }
        guard let first: Node = operand(&self) else { return nil }
        var nodes: [Node] = [first]
        let isAll: Bool = takeKeyword("and")
        guard isAll || (allowsOr && takeKeyword("or")) else { return first }
        repeat {
            guard let next: Node = operand(&self) else { return nil }
            nodes.append(next)
        } while takeKeyword(isAll ? "and" : "or")
        return combine(isAll ? .all : .any, nodes)
    }

    enum Operand {
        case parentheses(ConditionScanner)
        case unreadable
    }

    mutating func operand() -> Operand? {
        let isFunction: Bool = !name().isEmpty
        guard let inner: [Character] = parenthesized() else { return nil }
        skipWhitespace()
        guard !isFunction, depth < Self.deepestNesting else { return .unreadable }
        return .parentheses(ConditionScanner(chars: inner, depth: depth + 1))
    }

    // MARK: - Tokens

    mutating func skipWhitespace() {
        while index < chars.count, chars[index].isWhitespace { index += 1 }
    }

    mutating func name() -> String {
        let start: Int = index
        while index < chars.count, Self.isNameCharacter(chars[index]) { index += 1 }
        return String(chars[start..<index])
    }

    mutating func takeKeyword(_ keyword: String) -> Bool {
        let end: Int = index + keyword.count
        guard end < chars.count, chars[end].isWhitespace, String(chars[index..<end]).lowercased() == keyword else { return false }
        index = end
        skipWhitespace()
        return true
    }

    func splitAtCommas() -> [ConditionScanner] {
        var parts: [ConditionScanner] = []
        var scanner: ConditionScanner = self
        var start: Int = index
        while scanner.index < chars.count {
            if chars[scanner.index] == "," {
                parts.append(ConditionScanner(Array(chars[start..<scanner.index])))
                start = scanner.index + 1
            } else if chars[scanner.index] == "(", scanner.parenthesized() != nil {
                continue
            }
            scanner.index += 1
        }
        return parts + [ConditionScanner(Array(chars[min(start, chars.count)...]))]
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

    static func isNameCharacter(_ c: Character) -> Bool {
        return c.isLetter || c.isNumber || c == "-" || c == "_"
    }
}
