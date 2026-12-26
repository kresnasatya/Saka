import Foundation

// MARK: - TrackListParser

// CSS Grid 1 §7.2
struct TrackListParser {
    let units: RelativeLengths

    func parse(_ raw: String) -> TrackList? {
        let value: String = GridValueScanner.normalized(raw)
        if value == "none" { return TrackList.none }
        guard let parts: [String] = GridValueScanner.components(value), !parts.isEmpty else { return nil }
        var list: TrackList = .none
        for part: String in parts {
            guard add(part, to: &list) else { return nil }
        }
        if list.repetition != nil, !list.tracks.allSatisfy(\.isFixed) { return nil }
        return list
    }

    private func add(_ part: String, to list: inout TrackList) -> Bool {
        guard let arguments: [String] = arguments(of: "repeat", in: part) else {
            guard let size: TrackSize = size(part) else { return false }
            append([size], count: 1, to: &list)
            return true
        }
        guard arguments.count == 2, let parts: [String] = GridValueScanner.components(arguments[1]), !parts.isEmpty else { return false }
        let sizes: [TrackSize] = parts.compactMap(size)
        guard sizes.count == parts.count else { return false }
        switch arguments[0] {
        case "auto-fill", "auto-fit":
            guard list.repetition == nil, sizes.allSatisfy(\.isFixed) else { return false }
            list.repetition = TrackList.Repetition(index: list.tracks.count, tracks: Array(sizes.prefix(GridStyle.trackLimit)), dropsEmpty: arguments[0] == "auto-fit")
        default:
            guard let count: Int = GridValueScanner.integer(arguments[0]), count > 0 else { return false }
            append(sizes, count: count, to: &list)
        }
        return true
    }

    // CSS Grid 1 §5.4: columns past the limit are left out.
    private func append(_ sizes: [TrackSize], count: Int, to list: inout TrackList) {
        for _ in 0..<min(count, GridStyle.trackLimit) {
            let room: Int = GridStyle.trackLimit - list.tracks.count
            guard room > 0 else { return }
            list.tracks += sizes.prefix(room)
        }
    }

    // MARK: - Sizes

    private func size(_ value: String) -> TrackSize? {
        guard let arguments: [String] = arguments(of: "minmax", in: value) else { return breadth(value).map({ TrackSize($0) }) }
        guard arguments.count == 2, let minimum: TrackSize.Breadth = breadth(arguments[0]), let maximum: TrackSize.Breadth = breadth(arguments[1]) else { return nil }
        if case .fraction = minimum { return nil }
        return TrackSize(minimum: minimum, maximum: maximum)
    }

    private func breadth(_ value: String) -> TrackSize.Breadth? {
        switch value {
        case "auto": return .auto
        case "min-content": return .minContent
        case "max-content": return .maxContent
        default: break
        }
        if value.hasSuffix("fr") {
            guard let factor: Double = Double(value.dropLast(2)), factor.isFinite, factor >= 0 else { return nil }
            return .fraction(CGFloat(factor))
        }
        return units.positiveLength(value).map({ TrackSize.Breadth.length($0) })
    }

    // MARK: - Functions

    private func arguments(of name: String, in value: String) -> [String]? {
        guard value.hasPrefix(name + "("), value.hasSuffix(")") else { return nil }
        let inner: String = String(value.dropFirst(name.count + 1).dropLast())
        return CSSValueParser.splitOutsiteParentheses(inner, separator: ",").map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
    }
}
