// MARK: - FieldValidity

// HTML §4.10.21.1: the problems a field can have, in the order of the ValidityState attributes.
struct FieldValidity: OptionSet {
    let rawValue: Int

    static let valueMissing: FieldValidity = FieldValidity(rawValue: 1 << 0)
    static let typeMismatch: FieldValidity = FieldValidity(rawValue: 1 << 1)
    static let patternMismatch: FieldValidity = FieldValidity(rawValue: 1 << 2)
    static let tooLong: FieldValidity = FieldValidity(rawValue: 1 << 3)
    static let tooShort: FieldValidity = FieldValidity(rawValue: 1 << 4)
    static let rangeUnderflow: FieldValidity = FieldValidity(rawValue: 1 << 5)
    static let rangeOverflow: FieldValidity = FieldValidity(rawValue: 1 << 6)
    static let stepMismatch: FieldValidity = FieldValidity(rawValue: 1 << 7)
    static let badInput: FieldValidity = FieldValidity(rawValue: 1 << 8)
    static let customError: FieldValidity = FieldValidity(rawValue: 1 << 9)

    // HTML §4.10.5, the table of attributes, §4.10.7 and §4.10.11
    static func appliesRequired(to tag: String?, type: String?) -> Bool {
        switch tag {
        case "select", "textarea": return true
        case "input": return !["button", "color", "hidden", "image", "range", "reset", "submit"].contains(type?.lowercased())
        default: return false
        }
    }
}
