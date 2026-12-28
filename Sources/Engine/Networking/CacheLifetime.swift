import Foundation

// MARK: - CacheLifetime

// RFC 9111 §4.2: an answer is fresh until its lifetime is over. Saka does not keep an answer that has
// no lifetime, or that must be validated before each use.
enum CacheLifetime {
    static func end(for headers: [String: String], now: Date) -> Date? {
        let directives: [String: String] = directives(in: headers["cache-control"] ?? "")
        guard directives["no-store"] == nil, directives["no-cache"] == nil, !dependsOnTheRequest(headers["vary"] ?? ""),
            let lifetime: Double = lifetime(directives["max-age"], headers)
        else { return nil }
        let left: Double = lifetime - age(headers, now: now)
        return left > 0 ? now.addingTimeInterval(left) : nil
    }

    // RFC 9111 §4.2.1: max-age wins over Expires, and the first of two values counts.
    private static func lifetime(_ maxAge: String?, _ headers: [String: String]) -> Double? {
        if let maxAge: String { return seconds(maxAge) }
        guard let expires: Date = headers["expires"].flatMap({ date($0) }), let sent: Date = headers["date"].flatMap({ date($0) }) else { return nil }
        return expires.timeIntervalSince(sent)
    }

    // RFC 9111 §4.2.3
    private static func age(_ headers: [String: String], now: Date) -> Double {
        let apparent: Double = headers["date"].flatMap({ date($0) }).map({ now.timeIntervalSince($0) }) ?? 0
        return max(0, apparent, headers["age"].flatMap({ seconds($0) }) ?? 0)
    }

    // RFC 9111 §4.1: requests that use the cache differ only in these two fields.
    private static func dependsOnTheRequest(_ vary: String) -> Bool {
        return vary.split(separator: ",").contains(where: { ["*", "cookie", "referer"].contains(trimmed($0).lowercased()) })
    }

    // MARK: - Reading the fields

    // RFC 9111 §5.2
    private static func directives(in header: String) -> [String: String] {
        var directives: [String: String] = [:]
        for part: Substring in header.split(separator: ",") {
            let pieces: [Substring] = part.split(separator: "=", maxSplits: 1)
            guard let name: String = pieces.first.map({ trimmed($0).lowercased() }), directives[name] == nil else { continue }
            directives[name] = pieces.count > 1 ? trimmed(pieces[1]).trimmingCharacters(in: CharacterSet(charactersIn: "\"")) : ""
        }
        return directives
    }

    // RFC 9111 §1.2.2: a number that is too big counts as 2^31.
    private static func seconds(_ text: String) -> Double? {
        let digits: String = trimmed(text[...])
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Double(min(Int(digits) ?? Int.max, 1 << 31))
    }

    private static func trimmed(_ text: Substring) -> String {
        return text.trimmingCharacters(in: .whitespaces)
    }

    // RFC 9110 §5.6.7
    private static func date(_ text: String) -> Date? {
        return dateFormatter.date(from: text)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter: DateFormatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter
    }()
}
