// MARK: - Insets

// CSS Position 3 §3.1: an edge without a length is "auto".
struct Insets: Hashable {
    var top: Length?
    var right: Length?
    var bottom: Length?
    var left: Length?

    static let auto: Insets = Insets(top: nil, right: nil, bottom: nil, left: nil)
}
