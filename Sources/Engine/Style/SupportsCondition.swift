import Foundation

// MARK: - SupportsCondition

enum SupportsCondition {
    static func evaluate(_ text: String) -> Bool? {
        return evaluate(ConditionScanner(Array(text)))
    }

    private static func evaluate(_ condition: ConditionScanner) -> Bool? {
        var scanner: ConditionScanner = condition
        let result: Bool? = scanner.condition(operand: operand, combine: { (operation: ConditionOperator, results: [Bool]) -> Bool in
            switch operation {
            case .not: return !results[0]
            case .all: return results.allSatisfy({ $0 })
            case .any: return results.contains(true)
            }
        })
        return scanner.isAtEnd ? result : nil
    }

    // CSS Conditional 3 §6: whatever else fits in parentheses or a function is false.
    private static func operand(_ scanner: inout ConditionScanner) -> Bool? {
        switch scanner.operand() {
        case nil: return nil
        case .unreadable?: return false
        case .parentheses(let inner)?:
            if let declaration: (name: String, value: String) = declaration(inner.chars) {
                return DeclarationSupport.supports(declaration.name, declaration.value)
            }
            return evaluate(inner) ?? false
        }
    }

    private static func declaration(_ chars: [Character]) -> (name: String, value: String)? {
        let trimmed: ArraySlice<Character> = chars.drop(while: { $0.isWhitespace })
        let name: ArraySlice<Character> = trimmed.prefix(while: ConditionScanner.isNameCharacter)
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
}
