import Foundation

// MARK: - PreferredLanguages

enum PreferredLanguages {
    // HTML §8.10.1.2: scripts and requests are told the same list, the most preferred language first.
    static let tags: [String] = {
        let preferred: [String] = Locale.preferredLanguages
        return preferred.isEmpty ? ["en"] : preferred
    }()

    // RFC 9110 §12.5.4 and §12.4.2: a language without a weight is wanted most.
    static func header(for tags: [String]) -> String {
        return tags.enumerated().map({ (index: Int, tag: String) -> String in
            index == 0 ? tag : "\(tag);q=0.\(max(10 - index, 1))"
        }).joined(separator: ",")
    }
}
