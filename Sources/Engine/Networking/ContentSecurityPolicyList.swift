// MARK: - ContentSecurityPolicyList

struct ContentSecurityPolicyList {
    private var policies: [ContentSecurityPolicy]
    private let page: WebURL?

    init() {
        self.policies = []
        self.page = nil
    }

    // CSP Level 3 §2.2.2: a comma separates policies, and one without directives is dropped.
    init(header: String?, page: WebURL) {
        self.policies = (header ?? "").split(separator: ",")
            .map({ ContentSecurityPolicy(String($0)) })
            .filter({ !$0.isEmpty })
        self.page = page
    }

    mutating func append(_ policy: ContentSecurityPolicy) {
        policies.append(policy)
    }

    // CSP Level 3 §2.2: several policies can apply to one page. A request has to pass all of them.
    func allows(_ url: WebURL, for destination: FetchDestination) -> Bool {
        guard let page: WebURL, url.scheme != "about" else { return true }
        return policies.allSatisfy({ $0.allows(url, for: destination, from: page) })
    }

    // CSP Level 3 §4.2.3: inline code is blocked when any policy blocks it.
    func allows(_ code: String, as kind: InlineScriptKind) -> Bool {
        return policies.allSatisfy({ $0.allows(code, as: kind) })
    }

    // CSP Level 3 §4.4.1: every policy has to allow running text as code.
    var allowsStringCompilation: Bool {
        return policies.allSatisfy({ $0.allowsStringCompilation })
    }

    // Trusted Types §4.2.5
    func allowsTrustedTypePolicy(_ name: String, isTaken: Bool) -> Bool {
        return policies.allSatisfy({ $0.allowsTrustedTypePolicy(name, isTaken: isTaken) })
    }
}
