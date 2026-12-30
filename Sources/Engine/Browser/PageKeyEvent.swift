// MARK: - PageKeyEvent

struct PageKeyEvent {
    enum Kind: String {
        case down = "keydown"
        case press = "keypress"
        case up = "keyup"
    }

    let kind: Kind
    let input: KeyInput
}

// MARK: - Script value

extension PageKeyEvent {
    var scriptValue: ScriptValue {
        let character: Int = kind == .press ? LegacyKeyCode.number(forText: input.text ?? "") : 0
        return .object([
            "type": kind.rawValue.scriptValue, "key": input.key.scriptValue, "code": input.code.scriptValue, "location": input.location.scriptValue,
            "modifiers": input.modifiers.rawValue.scriptValue, "repeat": input.isRepeat.scriptValue,
            "charCode": character.scriptValue, "keyCode": (kind == .press ? character : LegacyKeyCode.number(for: input)).scriptValue,
        ])
    }
}
