// MARK: - PageMouseEvent

struct PageMouseEvent {
    let type: String
    let input: MouseInput
    var button: Int = 0
    var buttons: Int = 0
}

// MARK: - Script value

extension PageMouseEvent {
    var scriptValue: ScriptValue {
        return .object([
            "type": type.scriptValue, "detail": input.clickCount.scriptValue, "modifiers": input.modifiers.rawValue.scriptValue,
            "clientX": Double(input.position.x).scriptValue, "clientY": Double(input.position.y).scriptValue,
            "screenX": Double(input.screen.x).scriptValue, "screenY": Double(input.screen.y).scriptValue,
            "button": button.scriptValue, "buttons": buttons.scriptValue,
        ])
    }
}
