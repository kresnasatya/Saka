// MARK: - TrustedTypesDirective

// Trusted Types §4.2.2
struct TrustedTypesDirective {
    private let names: Set<String>
    private let allowsAnyName: Bool
    private let allowsDuplicates: Bool

    init(_ words: some Sequence<Substring>) {
        let words: [String] = words.map({ String($0) })
        self.names = Set(words.filter({ $0.utf8.allSatisfy({ Self.isNameByte($0) }) }))
        self.allowsAnyName = words.contains("*")
        self.allowsDuplicates = words.contains(where: { $0.lowercased() == "'allow-duplicates'" })
    }

    // Trusted Types §4.2.5
    func allows(_ name: String, isTaken: Bool) -> Bool {
        guard allowsAnyName || names.contains(name) else { return false }
        return !isTaken || allowsDuplicates
    }

    private static func isNameByte(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "0")...UInt8(ascii: "9"): return true
        default: return "-#=_/@.%".utf8.contains(byte)
        }
    }
}
