// MARK: - LegacyKeyCode

// UI Events §7.3
enum LegacyKeyCode {
    // UI Events §7.3.3
    private static let named: [String: Int] = [
        "Backspace": 8, "Tab": 9, "Enter": 13, "Shift": 16, "Control": 17, "Alt": 18, "CapsLock": 20, "Escape": 27, " ": 32, "PageUp": 33, "PageDown": 34, "End": 35, "Home": 36,
        "ArrowLeft": 37, "ArrowUp": 38, "ArrowRight": 39, "ArrowDown": 40, "Delete": 46,
    ]
    // UI Events §7.3.4
    private static let punctuation: [String: Int] = [
        "Semicolon": 186, "Equal": 187, "Comma": 188, "Minus": 189, "Period": 190, "Slash": 191, "Backquote": 192, "BracketLeft": 219, "Backslash": 220, "BracketRight": 221, "Quote": 222,
    ]
    private static let system: [String: Int] = [
        "MetaLeft": 91, "MetaRight": 93, "NumpadMultiply": 106, "NumpadAdd": 107, "NumpadSubtract": 109, "NumpadDecimal": 110, "NumpadDivide": 111,
    ]

    static func number(for input: KeyInput) -> Int {
        if let number: Int = named[input.key] ?? system[input.code] ?? punctuation[input.code] { return number }
        if let digit: Int = number(after: "Numpad", in: input.code) { return 96 + digit }
        if let digit: Int = number(after: "Digit", in: input.code) { return 48 + digit }
        if let position: Int = number(after: "F", in: input.code) { return 111 + position }
        let letter: String = input.code.hasPrefix("Key") ? String(input.code.dropFirst(3)) : ""
        return [input.key.uppercased(), letter].compactMap({ $0.utf8.count == 1 ? $0.utf8.first : nil }).first(where: { (0x41...0x5A).contains($0) }).map({ Int($0) }) ?? 0
    }

    // UI Events §7.3.2: Saka gives the number of the character.
    static func number(forText text: String) -> Int {
        return text.unicodeScalars.first.map({ Int($0.value) }) ?? 0
    }

    private static func number(after prefix: String, in code: String) -> Int? {
        return code.hasPrefix(prefix) ? Int(code.dropFirst(prefix.count)) : nil
    }
}
