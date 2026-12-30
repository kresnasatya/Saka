// MARK: - KeyModifiers

public struct KeyModifiers: OptionSet, Sendable {
    public let rawValue: Int

    public static let shift: KeyModifiers = KeyModifiers(rawValue: 1)
    public static let control: KeyModifiers = KeyModifiers(rawValue: 2)
    public static let option: KeyModifiers = KeyModifiers(rawValue: 4)
    public static let command: KeyModifiers = KeyModifiers(rawValue: 8)
    public static let capsLock: KeyModifiers = KeyModifiers(rawValue: 16)

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }
}
