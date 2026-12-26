import Foundation

// MARK: - TrackListParser

// CSS Grid 1 §7.2
struct TrackListParser {
    let units: RelativeLengths

    func parse(_ raw: String) -> [TrackSize]? {
        let value: String = GridValueScanner.normalized(raw)
        if value == "none" { return [] }
        guard let parts: [String] = GridValueScanner.components(value), !parts.isEmpty, parts.count <= GridStyle.trackLimit else { return nil }
        var tracks: [TrackSize] = []
        for part: String in parts {
            guard let breadth: TrackSize.Breadth = breadth(part) else { return nil }
            tracks.append(TrackSize(breadth))
        }
        return tracks
    }

    // MARK: - Sizes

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
}
