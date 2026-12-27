// MARK: - ContentSecurityPolicy

struct ContentSecurityPolicy {
    private let directives: [String: [CSPSourceExpression]]
    private let trustedTypes: TrustedTypesDirective?

    var isEmpty: Bool { directives.isEmpty }

    // CSP Level 3 §2.2.1: directive names are case-insensitive, and only the first directive
    // with a given name counts.
    init(_ serialized: String) {
        var directives: [String: [CSPSourceExpression]] = [:]
        var trustedTypes: TrustedTypesDirective?
        for token: Substring in serialized.split(separator: ";") {
            let words: [Substring] = token.split(whereSeparator: { (c: Character) -> Bool in c.isASCII && c.isWhitespace })
            guard let name: String = words.first?.lowercased(), directives[name] == nil else { continue }
            directives[name] = words.dropFirst().compactMap({ CSPSourceExpression(String($0)) })
            if name == "trusted-types" { trustedTypes = TrustedTypesDirective(words.dropFirst()) }
        }
        self.directives = directives
        self.trustedTypes = trustedTypes
    }

    // CSP Level 3 §6.8.4: only the most specific directive present decides.
    func allows(_ url: WebURL, for destination: FetchDestination, from page: WebURL) -> Bool {
        guard let sources: [CSPSourceExpression] = sources(for: destination.directives) else { return true }
        // CSP Level 3 §6.7.2.3: an empty nonce matches nothing.
        if !destination.nonce.isEmpty, sources.contains(.nonce(destination.nonce)) { return true }
        // CSP Level 3 §6.7.1.1: 'strict-dynamic' ignores the listed addresses and trusts
        // only scripts that another script added.
        if case .script(_, let isParserInserted) = destination, sources.contains(.strictDynamic) {
            return !isParserInserted
        }
        return sources.contains(where: { $0.matches(url, from: page) })
    }

    // CSP Level 3 §6.7.3.3: 'unsafe-inline', then the nonce, then hashes. Hashes cover event
    // handlers only together with 'unsafe-hashes'.
    func allows(_ code: String, as kind: InlineScriptKind) -> Bool {
        guard let sources: [CSPSourceExpression] = sources(for: kind.directives) else { return true }
        if sources.contains(.unsafeInline), !sources.contains(where: { $0.overridesUnsafeInline }) { return true }
        if !kind.nonce.isEmpty, sources.contains(.nonce(kind.nonce)) { return true }
        if case .eventHandler = kind, !sources.contains(.unsafeHashes) { return false }
        return sources.contains(where: { $0.matches(code) })
    }

    // CSP Level 3 §4.4.1: script-src decides, or default-src when there is no script-src.
    var allowsStringCompilation: Bool {
        guard let sources: [CSPSourceExpression] = directives["script-src"] ?? directives["default-src"] else { return true }
        return sources.contains(.unsafeEval)
    }

    // Trusted Types §4.2.5
    func allowsTrustedTypePolicy(_ name: String, isTaken: Bool) -> Bool {
        return trustedTypes?.allows(name, isTaken: isTaken) ?? true
    }

    private func sources(for names: [String]) -> [CSPSourceExpression]? {
        return names.first(where: { directives[$0] != nil }).flatMap({ directives[$0] })
    }
}
