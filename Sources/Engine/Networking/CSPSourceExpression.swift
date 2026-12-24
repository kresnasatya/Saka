import Foundation

// MARK: - CSPSourceExpression

enum CSPSourceExpression: Equatable {
    case any
    case selfOrigin
    case strictDynamic
    case unsafeEval
    case unsafeInline
    case unsafeHashes
    case nonce(String)
    case hash(CSPHashSource)
    case scheme(String)
    case host(CSPHostSource)

    // CSP Level 3 §2.3.1. Saka drops 'none' and the keywords it does not act on, so they
    // match nothing.
    init?(_ text: String) {
        let lowered: String = text.lowercased()
        if lowered == "*" {
            self = .any
        } else if lowered == "'self'" {
            self = .selfOrigin
        } else if lowered == "'strict-dynamic'" {
            self = .strictDynamic
        } else if lowered == "'unsafe-eval'" {
            self = .unsafeEval
        } else if lowered == "'unsafe-inline'" {
            self = .unsafeInline
        } else if lowered == "'unsafe-hashes'" {
            self = .unsafeHashes
        } else if let hash: CSPHashSource = CSPHashSource(text) {
            self = .hash(hash)
        } else if lowered.hasPrefix("'nonce-"), lowered.hasSuffix("'") {
            let value: String = String(text.dropFirst("'nonce-".count).dropLast())
            guard !value.isEmpty else { return nil }
            self = .nonce(value)
        } else if lowered.hasSuffix(":"), CSPHostSource.isScheme(lowered.dropLast()) {
            self = .scheme(String(lowered.dropLast()))
        } else if let host: CSPHostSource = CSPHostSource(text) {
            self = .host(host)
        } else {
            return nil
        }
    }

    // CSP Level 3 §6.7.2.8
    func matches(_ url: WebURL, from page: WebURL) -> Bool {
        switch self {
        case .any:
            return url.scheme == "http" || url.scheme == "https" || url.scheme == page.scheme
        case .selfOrigin:
            return Self.isSelf(url, page)
        case .scheme(let scheme):
            return CSPHostSource.scheme(scheme, matches: url.scheme)
        case .host(let host):
            return host.matches(url, from: page)
        case .strictDynamic, .unsafeEval, .unsafeInline, .unsafeHashes, .nonce, .hash:
            return false
        }
    }

    func matches(_ code: String) -> Bool {
        guard case .hash(let hash) = self else { return false }
        return hash.matches(code)
    }

    // CSP Level 3 §6.7.3.2: a nonce, a hash, or 'strict-dynamic' switches 'unsafe-inline' off.
    var overridesUnsafeInline: Bool {
        switch self {
        case .strictDynamic, .nonce, .hash: return true
        case .any, .selfOrigin, .unsafeEval, .unsafeInline, .unsafeHashes, .scheme, .host: return false
        }
    }

    // CSP Level 3 §6.7.2.8: 'self' also covers the https copy of an http page, when both use
    // the same port or their default ports.
    private static func isSelf(_ url: WebURL, _ page: WebURL) -> Bool {
        guard url.host.lowercased() == page.host.lowercased() else { return false }
        if url.scheme == page.scheme, url.port == page.port { return true }
        let samePort: Bool = url.port == page.port || (url.usesDefaultPort && page.usesDefaultPort)
        return samePort && url.scheme == "https"
    }
}
