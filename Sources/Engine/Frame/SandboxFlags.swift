// MARK: - SandboxFlags

// HTML §7.1.5: each flag is a restriction, and a token of the sandbox attribute lifts it. Saka
// knows only the ones that decide what a frame can do to other frames.
struct SandboxFlags: OptionSet, Sendable {
    static let origin: SandboxFlags = SandboxFlags(rawValue: 1 << 0)
    static let topNavigation: SandboxFlags = SandboxFlags(rawValue: 1 << 1)
    static let navigation: SandboxFlags = SandboxFlags(rawValue: 1 << 2)

    private static let liftedBy: [String: SandboxFlags] = [
        "allow-same-origin": .origin, "allow-top-navigation": .topNavigation,
    ]

    let rawValue: Int
}

extension SandboxFlags {
    init(attribute: String?) {
        guard let attribute: String else {
            self = []
            return
        }
        self = [.origin, .topNavigation, .navigation]
        for token: Substring in attribute.lowercased().split(whereSeparator: { $0.isWhitespace }) {
            subtract(Self.liftedBy[String(token)] ?? [])
        }
    }
}
