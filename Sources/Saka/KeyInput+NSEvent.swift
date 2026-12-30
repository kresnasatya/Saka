import AppKit
import Carbon.HIToolbox
import Engine

// MARK: - KeyInput from AppKit

extension KeyInput {
    static func inputs(for event: NSEvent) -> [KeyInput] {
        let code: String = KeyTable.codes[Int(event.keyCode)] ?? ""
        let modifiers: KeyModifiers = KeyModifiers(event.modifierFlags)
        let keys: [String] = KeyTable.named[Int(event.keyCode)].map({ [$0] }) ?? characters(of: event)
        return keys.map({ KeyInput(key: $0, code: code, modifiers: modifiers, isRepeat: event.isARepeat) })
    }

    // UI Events key §2: Control and Command do not change the value, and a dead key has the value "Dead".
    private static func characters(of event: NSEvent) -> [String] {
        let flags: NSEvent.ModifierFlags = event.modifierFlags
        let isShortcut: Bool = !flags.isDisjoint(with: [.control, .command])
        let text: String = (isShortcut ? event.characters(byApplyingModifiers: flags.subtracting([.control, .command])) : event.characters) ?? ""
        guard !text.isEmpty else { return ["Dead"] }
        let functionKeys: ClosedRange<UInt32> = 0xF700...0xF8FF
        let isText: Bool = text.unicodeScalars.allSatisfy({ (scalar: Unicode.Scalar) -> Bool in
            scalar.properties.generalCategory != .control && !functionKeys.contains(scalar.value)
        })
        return isText ? text.map({ String($0) }) : ["Unidentified"]
    }
}

// MARK: - ModifierKeyChange

struct ModifierKeyChange {
    let input: KeyInput
    let isPressed: Bool

    init?(_ event: NSEvent) {
        guard let entry: (key: String, code: String, mask: UInt) = KeyTable.modifiers[Int(event.keyCode)] else { return nil }
        self.input = KeyInput(key: entry.key, code: entry.code, modifiers: KeyModifiers(event.modifierFlags))
        self.isPressed = event.modifierFlags.rawValue & entry.mask != 0
    }
}

// MARK: - KeyTable

private enum KeyTable {
    static let modifiers: [Int: (key: String, code: String, mask: UInt)] = [
        kVK_Shift: ("Shift", "ShiftLeft", UInt(NX_DEVICELSHIFTKEYMASK)), kVK_RightShift: ("Shift", "ShiftRight", UInt(NX_DEVICERSHIFTKEYMASK)),
        kVK_Control: ("Control", "ControlLeft", UInt(NX_DEVICELCTLKEYMASK)), kVK_RightControl: ("Control", "ControlRight", UInt(NX_DEVICERCTLKEYMASK)),
        kVK_Option: ("Alt", "AltLeft", UInt(NX_DEVICELALTKEYMASK)), kVK_RightOption: ("Alt", "AltRight", UInt(NX_DEVICERALTKEYMASK)),
        kVK_Command: ("Meta", "MetaLeft", UInt(NX_DEVICELCMDKEYMASK)), kVK_RightCommand: ("Meta", "MetaRight", UInt(NX_DEVICERCMDKEYMASK)),
        kVK_CapsLock: ("CapsLock", "CapsLock", NSEvent.ModifierFlags.capsLock.rawValue),
    ]

    static let named: [Int: String] = [
        kVK_Return: "Enter", kVK_ANSI_KeypadEnter: "Enter", kVK_Tab: "Tab", kVK_Space: " ", kVK_Delete: "Backspace", kVK_ForwardDelete: "Delete", kVK_Escape: "Escape", kVK_ANSI_KeypadClear: "Clear",
        kVK_LeftArrow: "ArrowLeft", kVK_RightArrow: "ArrowRight", kVK_UpArrow: "ArrowUp", kVK_DownArrow: "ArrowDown", kVK_Home: "Home", kVK_End: "End", kVK_PageUp: "PageUp", kVK_PageDown: "PageDown", kVK_Help: "Help",
    ].merging(functionKeys, uniquingKeysWith: { old, _ in old })

    static let codes: [Int: String] = [
        kVK_Return: "Enter", kVK_ANSI_KeypadEnter: "NumpadEnter", kVK_Tab: "Tab", kVK_Space: "Space", kVK_Delete: "Backspace", kVK_ForwardDelete: "Delete", kVK_Escape: "Escape", kVK_ANSI_KeypadClear: "NumLock",
        kVK_LeftArrow: "ArrowLeft", kVK_RightArrow: "ArrowRight", kVK_UpArrow: "ArrowUp", kVK_DownArrow: "ArrowDown", kVK_Home: "Home", kVK_End: "End", kVK_PageUp: "PageUp", kVK_PageDown: "PageDown", kVK_Help: "Help",
        kVK_ANSI_Semicolon: "Semicolon", kVK_ANSI_Equal: "Equal", kVK_ANSI_Comma: "Comma", kVK_ANSI_Minus: "Minus", kVK_ANSI_Period: "Period", kVK_ANSI_Slash: "Slash", kVK_ANSI_Grave: "Backquote",
        kVK_ANSI_LeftBracket: "BracketLeft", kVK_ANSI_Backslash: "Backslash", kVK_ANSI_RightBracket: "BracketRight", kVK_ANSI_Quote: "Quote", kVK_ISO_Section: "IntlBackslash",
        kVK_ANSI_KeypadMultiply: "NumpadMultiply", kVK_ANSI_KeypadPlus: "NumpadAdd", kVK_ANSI_KeypadMinus: "NumpadSubtract", kVK_ANSI_KeypadDecimal: "NumpadDecimal", kVK_ANSI_KeypadDivide: "NumpadDivide", kVK_ANSI_KeypadEquals: "NumpadEqual",
    ].merging(functionKeys, uniquingKeysWith: { old, _ in old }).merging(letters, uniquingKeysWith: { old, _ in old }).merging(digits, uniquingKeysWith: { old, _ in old })

    private static let functionKeys: [Int: String] = numbered("F", from: 1, [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ])

    private static let digits: [Int: String] = numbered("Digit", from: 0, [
        kVK_ANSI_0, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9,
    ]).merging(numbered("Numpad", from: 0, [
        kVK_ANSI_Keypad0, kVK_ANSI_Keypad1, kVK_ANSI_Keypad2, kVK_ANSI_Keypad3, kVK_ANSI_Keypad4, kVK_ANSI_Keypad5, kVK_ANSI_Keypad6, kVK_ANSI_Keypad7, kVK_ANSI_Keypad8, kVK_ANSI_Keypad9,
    ]), uniquingKeysWith: { old, _ in old })

    private static let letters: [Int: String] = Dictionary(uniqueKeysWithValues: zip([
        kVK_ANSI_A, kVK_ANSI_B, kVK_ANSI_C, kVK_ANSI_D, kVK_ANSI_E, kVK_ANSI_F, kVK_ANSI_G, kVK_ANSI_H, kVK_ANSI_I, kVK_ANSI_J, kVK_ANSI_K, kVK_ANSI_L, kVK_ANSI_M,
        kVK_ANSI_N, kVK_ANSI_O, kVK_ANSI_P, kVK_ANSI_Q, kVK_ANSI_R, kVK_ANSI_S, kVK_ANSI_T, kVK_ANSI_U, kVK_ANSI_V, kVK_ANSI_W, kVK_ANSI_X, kVK_ANSI_Y, kVK_ANSI_Z,
    ], "ABCDEFGHIJKLMNOPQRSTUVWXYZ".map({ "Key\($0)" })))

    private static func numbered(_ prefix: String, from start: Int, _ keys: [Int]) -> [Int: String] {
        return Dictionary(uniqueKeysWithValues: keys.enumerated().map({ (key: $0.element, value: "\(prefix)\(start + $0.offset)") }))
    }
}
