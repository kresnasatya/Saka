// MARK: - InsetDeclaration

// CSS Position 3 §3.1 and §3.2
enum InsetDeclaration {
    static let shorthand: String = "inset"
    static let edges: [String] = ["top", "right", "bottom", "left"]
    static let names: Set<String> = Set(edges + [shorthand])
    private static let wideKeywords: Set<String> = ["inherit", "initial", "unset", "revert", "revert-layer"]

    static func longhands(of name: String, value raw: String) -> [String: String]? {
        let value: String = GridValueScanner.normalized(raw)
        let targets: [String] = name == shorthand ? edges : [name]
        if wideKeywords.contains(value) {
            return Dictionary(uniqueKeysWithValues: targets.map({ ($0, value) }))
        }
        guard let parts: [String] = GridValueScanner.components(value), !parts.isEmpty, parts.count <= targets.count,
            parts.allSatisfy(isValid)
        else { return nil }
        let right: String = parts.count > 1 ? parts[1] : parts[0]
        let values: [String] = [parts[0], right, parts.count > 2 ? parts[2] : parts[0], parts.count > 3 ? parts[3] : right]
        return Dictionary(uniqueKeysWithValues: zip(targets, values))
    }

    private static func isValid(_ value: String) -> Bool {
        let units: RelativeLengths = RelativeLengths(font: TextStyle.initial.font, document: .initial)
        return value == "auto" || units.signedLength(value) != nil
    }
}
