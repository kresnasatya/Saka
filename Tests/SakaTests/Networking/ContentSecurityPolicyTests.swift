import Testing

@testable import Engine

@Suite
struct ContentSecurityPolicyTests {
    private static let page: String = "https://example.com/page"

    // MARK: - Source expressions

    @Test(arguments: [
        ("'self'", "https://example.com/x", true),
        ("'SELF'", "https://example.com/x", true),
        ("'self'", "https://example.com:8443/x", false),
        ("'self'", "http://example.com/x", false),
        ("'self'", "https://www.example.com/x", false),
        ("'none'", "https://example.com/x", false),
        ("'none' https://a.com", "https://a.com/x", true),
        ("", "https://example.com/x", false),
        ("*", "http://a.com/x", true),
        ("*", "data:text/css,p{}", false),
        ("data:", "data:text/css,p{}", true),
        ("https:", "https://a.com/x", true),
        ("https:", "http://a.com/x", false),
        ("http:", "https://a.com/x", true),
        ("a.com", "https://a.com/x", true),
        ("a.com", "http://a.com/x", false),
        ("A.com", "https://a.com/x", true),
        ("http://a.com", "https://a.com/x", true),
        ("https://a.com", "https://a.com:8443/x", false),
        ("https://a.com:8443", "https://a.com:8443/x", true),
        ("https://a.com:*", "https://a.com:8443/x", true),
        ("*.a.com", "https://b.c.a.com/x", true),
        ("*.a.com", "https://a.com/x", false),
        ("*.a.com", "https://nota.com/x", false),
        ("a.com/js/", "https://a.com/js/x.js?v=1", true),
        ("a.com/js/", "https://a.com/other/x.js", false),
        ("a.com/js/x.js", "https://a.com/js/x.js?v=1", true),
        ("a.com/js", "https://a.com/js/x.js", false),
        ("a.com/a%20b", "https://a.com/a%20b", true),
        ("https://", "https://a.com/x", false),
        ("a.com:port", "https://a.com/x", false),
        ("'unsafe-inline'", "https://a.com/x", false),
        ("'self", "https://example.com/x", false),
    ])
    func matches(sources: String, address: String, expected: Bool) {
        let policy: ContentSecurityPolicyList = Self.policy("img-src \(sources)")
        #expect(policy.allows(WebURL(address), for: .image) == expected)
    }

    @Test func selfOnAnInsecurePageAllowsTheSecureCopy() {
        let policy: ContentSecurityPolicyList = ContentSecurityPolicyList(header: "img-src 'self'", page: WebURL("http://example.com/"))
        #expect(policy.allows(WebURL("https://example.com/x"), for: .image))
        #expect(policy.allows(WebURL("http://example.com/x"), for: .image))
        #expect(!policy.allows(WebURL("https://example.com:8443/x"), for: .image))
    }

    // MARK: - Directives

    @Test(arguments: [
        ("script-src-elem 'self'; script-src 'none'", true, true),
        ("script-src 'self'; default-src 'none'", true, false),
        ("default-src 'self'", true, true),
        ("DEFAULT-SRC 'none'", false, false),
        ("frame-src 'self'; child-src 'none'", true, true),
        ("child-src 'none'", true, false),
        ("script-src 'self'; script-src 'none'", true, true),
        ("  ; ;\t;", true, true),
        ("nonsense", true, true),
        ("script-src", false, true),
        ("script-src\t'self'  \n https://a.com", true, true),
        ("script-src 'none', default-src 'self'", false, true),
        ("script-src 'self',", true, true),
    ])
    func chooseTheMostSpecificDirective(header: String, script: Bool, frame: Bool) {
        let policy: ContentSecurityPolicyList = Self.policy(header)
        let address: WebURL = WebURL("https://example.com/x")
        #expect(policy.allows(address, for: .script(nonce: "", isParserInserted: true)) == script)
        #expect(policy.allows(address, for: .frame) == frame)
    }

    @Test func noHeaderAllowsEverything() {
        let policy: ContentSecurityPolicyList = ContentSecurityPolicyList(header: nil, page: WebURL(Self.page))
        #expect(policy.allows(WebURL("http://a.com/x"), for: .connect))
    }

    @Test func aBlankFrameNeedsNoPermission() {
        #expect(Self.policy("default-src 'none'").allows(WebURL("about:blank"), for: .frame))
    }

    // MARK: - Nonces

    @Test(arguments: [
        ("'nonce-Ab1'", "Ab1", true), ("'nonce-Ab1'", "ab1", false), ("'NONCE-Ab1'", "Ab1", true), ("'nonce-'", "", false),
        ("'nonce-Ab1", "Ab1", false), ("'nonce-Ab1'", "", false),
    ])
    func nonces(sources: String, nonce: String, expected: Bool) {
        let policy: ContentSecurityPolicyList = Self.policy("default-src \(sources)")
        let address: WebURL = WebURL("https://a.com/x")
        #expect(policy.allows(address, for: .script(nonce: nonce, isParserInserted: true)) == expected)
        #expect(policy.allows(address, for: .style(nonce: nonce)) == expected)
        #expect(!policy.allows(address, for: .image))
    }

    @Test func strictDynamicTrustsOnlyScriptsAddedByScripts() {
        let policy: ContentSecurityPolicyList = Self.policy("script-src 'strict-dynamic' https://a.com 'nonce-n'")
        let address: WebURL = WebURL("https://a.com/x")
        #expect(!policy.allows(address, for: .script(nonce: "", isParserInserted: true)))
        #expect(policy.allows(address, for: .script(nonce: "n", isParserInserted: true)))
        #expect(policy.allows(WebURL("https://b.com/x"), for: .script(nonce: "", isParserInserted: false)))
    }

    @Test(arguments: [
        ("", true), ("img-src 'none'", true), ("script-src 'unsafe-eval'", true), ("script-src 'UNSAFE-EVAL'", true),
        ("script-src 'self'", false), ("script-src *", false), ("script-src 'none'", false), ("script-src", false),
        ("default-src 'self'", false), ("default-src 'unsafe-eval'", true),
        ("default-src 'none'; script-src 'unsafe-eval'", true), ("default-src 'unsafe-eval'; script-src 'self'", false),
        ("script-src-elem 'none'", true), ("script-src-elem 'unsafe-eval'; script-src 'self'", false),
        ("script-src 'unsafe-eval', script-src 'self'", false), ("script-src unsafe-eval", false),
    ])
    func runningTextAsCode(header: String, expected: Bool) {
        #expect(Self.policy(header).allowsStringCompilation == expected)
    }

    @Test(arguments: [
        ("", "a", true, true), ("img-src 'none'", "a", true, true), ("trusted-types a", "a", false, true), ("trusted-types a", "A", false, false), ("trusted-types a", "b", false, false),
        ("trusted-types a", "a", true, false), ("trusted-types a 'ALLOW-DUPLICATES'", "a", true, true), ("trusted-types *", "b", false, true), ("trusted-types *", "b", true, false),
        ("trusted-types", "a", false, false), ("trusted-types 'none'", "a", false, false), ("trusted-types 'none'", "'none'", false, false), ("trusted-types 'none' a", "a", false, true),
        ("trusted-types a&b", "a&b", false, false), ("TRUSTED-TYPES a; trusted-types b", "b", false, false), ("trusted-types a, trusted-types b", "a", false, false),
        ("trusted-types a b, trusted-types b", "b", false, true),
    ])
    func makingATrustedTypePolicy(header: String, name: String, isTaken: Bool, expected: Bool) {
        #expect(Self.policy(header).allowsTrustedTypePolicy(name, isTaken: isTaken) == expected)
    }

    private static func policy(_ header: String) -> ContentSecurityPolicyList {
        return ContentSecurityPolicyList(header: header, page: WebURL(page))
    }
}
