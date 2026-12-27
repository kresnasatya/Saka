// MARK: - ToggleKind

// HTML §4.10.5.1.15 and §4.10.5.1.16: the inputs that are either on or off.
enum ToggleKind: String {
    case checkbox
    case radio

    init?(inputType: String?) {
        guard let type: String = inputType?.lowercased() else { return nil }
        self.init(rawValue: type)
    }
}

extension ElementRef {
    var toggle: ToggleKind? { tag == "input" ? ToggleKind(inputType: attributes["type"]) : nil }
}
