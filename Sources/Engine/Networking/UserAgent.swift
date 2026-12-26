// MARK: - UserAgent

enum UserAgent {
    // RFC 9110 §10.1.5: products are listed in decreasing order of significance. Saka names
    // itself first; the products after it are there for sites that look for them.
    static let value: String =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Saka/0.1 AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.3 Safari/605.1.15"

    // HTML §8.10.1.1: one of the values named there. It fits the system named in the text above.
    static let platform: String = "MacIntel"
}
