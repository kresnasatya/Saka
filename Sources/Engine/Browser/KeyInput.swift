// MARK: - KeyInput

// UI Events key §3 and UI Events code §3 name the values of `key` and `code`.
public struct KeyInput: Sendable {
    public let key: String
    public let code: String
    public let modifiers: KeyModifiers
    public let isRepeat: Bool

    public init(key: String, code: String, modifiers: KeyModifiers = [], isRepeat: Bool = false) {
        self.key = key
        self.code = code
        self.modifiers = modifiers
        self.isRepeat = isRepeat
    }

    public init(typing character: Character) {
        let isLetter: Bool = character.isASCII && character.isLetter
        let isDigit: Bool = character.isASCII && character.isNumber
        switch character {
        case "\n": self.init(key: "Enter", code: "Enter")
        case " ": self.init(key: " ", code: "Space")
        case _ where isLetter: self.init(key: String(character), code: "Key\(character.uppercased())", modifiers: character.isUppercase ? .shift : [])
        case _ where isDigit: self.init(key: String(character), code: "Digit\(character)")
        default: self.init(key: String(character), code: "")
        }
    }

    // UI Events §3.5.2
    var location: Int {
        if code.hasPrefix("Numpad") { return 3 }
        guard ["Shift", "Control", "Alt", "Meta"].contains(key) else { return 0 }
        return code.hasSuffix("Left") ? 1 : code.hasSuffix("Right") ? 2 : 0
    }

    // UI Events key §2: a key that makes text has that text as its value, and all other values are longer names.
    var text: String? {
        guard modifiers.isDisjoint(with: [.control, .command]) else { return nil }
        if key == "Enter" { return "\r" }
        return key.count == 1 ? key : nil
    }
}
