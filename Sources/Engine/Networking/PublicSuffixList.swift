import Foundation

// MARK: - PublicSuffixList

struct PublicSuffixList {
    private static let shared: PublicSuffixList = PublicSuffixList(text: load())

    private var names: Set<String> = []
    private var wildcardParents: Set<String> = []
    private var exceptions: Set<String> = []

    static func registrableDomain(of host: String) -> String? {
        guard !IPAddress.isHostLiteral(host) else { return nil }
        let labels: [String] = host.split(separator: ".", omittingEmptySubsequences: false).map({ asciiLabel($0) })
        guard labels.count > 1, !labels.contains("") else { return nil }
        let start: Int = shared.suffixStart(in: labels)
        return start == 0 ? nil : labels[(start - 1)...].joined(separator: ".")
    }

    private func suffixStart(in labels: [String]) -> Int {
        let last: Int = labels.count - 1
        for start in 0..<last {
            let parent: String = labels[(start + 1)...].joined(separator: ".")
            let name: String = labels[start] + "." + parent
            if exceptions.contains(name) { return start + 1 }
            if names.contains(name) || wildcardParents.contains(parent) { return start }
        }
        return last
    }

    // MARK: - Reading the list

    private init(text: String) {
        for line: Substring.UTF8View in text.utf8.split(separator: UInt8(ascii: "\n")).map({ Substring($0).utf8 }) {
            guard line.first != UInt8(ascii: "/") else { continue }
            let rule: Substring = Substring(line.prefix(while: { $0 > UInt8(ascii: " ") }))
            if rule.hasPrefix("*.") {
                wildcardParents.insert(Self.asciiName(rule.dropFirst(2)))
            } else if rule.hasPrefix("!") {
                exceptions.insert(Self.asciiName(rule.dropFirst()))
            } else if !rule.isEmpty {
                names.insert(Self.asciiName(rule))
            }
        }
    }

    private static func load() -> String {
        guard let url: URL = EngineResources.bundle.url(forResource: "public_suffix_list", withExtension: "dat"),
            let text: String = try? String(contentsOf: url, encoding: .utf8)
        else { fatalError("public_suffix_list.dat not found in bundle") }
        return text
    }

    private static func asciiName(_ name: Substring) -> String {
        if name.utf8.allSatisfy({ $0 < 0x80 }) { return name.lowercased() }
        return name.split(separator: ".", omittingEmptySubsequences: false).map({ asciiLabel($0) }).joined(separator: ".")
    }

    // RFC 3490 §4.1 ToASCII
    private static func asciiLabel(_ label: Substring) -> String {
        if label.utf8.allSatisfy({ $0 < 0x80 }) { return label.lowercased() }
        return "xn--" + Punycode.encode(String(label).precomposedStringWithCanonicalMapping.lowercased())
    }
}
