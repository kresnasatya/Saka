import Testing

@testable import Engine

@Suite
struct InlineScriptPolicyTests {
    private static let code: String = "window.ran = true"
    private static let sha256: String = "'sha256-n9EN4HRuqAZWS3DkzeVa5nrYbAXf6rOQSDqdLq/Yc5c='"
    private static let sha384: String = "'sha384-m2XBFxbSCVx+2VWv/ug9fLmkkkSJPxac9dOTx3xGyBXn7QWxb48JCkcIiaB/I9p8'"
    private static let sha512: String =
        "'sha512-ej5bfc5PI4zdYXmm+CNph/6Nb6ukJiOrfEkh3llTPUa+kz2XWyKV2D3QY0KJ7GU1BfgePxM2JEZ8hjEIOboO3A=='"

    // MARK: - Source lists

    @Test(arguments: [
        ("'unsafe-inline'", true, true),
        ("'UNSAFE-INLINE'", true, true),
        ("'self'", false, false),
        ("*", false, false),
        ("https: data:", false, false),
        ("'none'", false, false),
        ("", false, false),
        ("'unsafe-eval'", false, false),
        ("'nonce-good'", true, false),
        ("'nonce-other'", false, false),
        ("'unsafe-inline' 'nonce-other'", false, false),
        ("'unsafe-inline' 'strict-dynamic'", false, false),
        ("'unsafe-inline' 'sha256-AAAA'", false, false),
        ("'unsafe-inline' 'sha256-not*base64'", true, true),
        ("'unsafe-inline' 'sha256-'", true, true),
        ("'unsafe-inline' 'md5-AAAA'", true, true),
        ("\(sha256)", true, false),
        ("\(sha384)", true, false),
        ("\(sha512)", true, false),
        ("'SHA256-n9EN4HRuqAZWS3DkzeVa5nrYbAXf6rOQSDqdLq/Yc5c='", true, false),
        ("'sha256-n9EN4HRuqAZWS3DkzeVa5nrYbAXf6rOQSDqdLq_Yc5c='", true, false),
        ("'sha384-n9EN4HRuqAZWS3DkzeVa5nrYbAXf6rOQSDqdLq/Yc5c='", false, false),
        ("'sha256-N9EN4HRuqAZWS3DkzeVa5nrYbAXf6rOQSDqdLq/Yc5c='", false, false),
        ("'unsafe-hashes' \(sha256)", true, true),
        ("'unsafe-hashes'", false, false),
    ])
    func sourceLists(sources: String, element: Bool, handler: Bool) {
        let policy: ContentSecurityPolicyList = Self.policy("script-src \(sources)")
        #expect(policy.allows(Self.code, as: .element(nonce: "good")) == element)
        #expect(policy.allows(Self.code, as: .eventHandler) == handler)
    }

    @Test func anEmptyNonceMatchesNothing() {
        #expect(!Self.policy("script-src 'nonce-good'").allows(Self.code, as: .element(nonce: "")))
        #expect(!Self.policy("script-src 'nonce-'").allows(Self.code, as: .element(nonce: "")))
    }

    // MARK: - Directives

    @Test(arguments: [
        ("", true, true),
        ("img-src 'none'", true, true),
        ("default-src 'self'", false, false),
        ("default-src 'none'; script-src 'unsafe-inline'", true, true),
        ("default-src 'unsafe-inline'; script-src 'none'", false, false),
        ("script-src 'unsafe-inline'; script-src-attr 'none'", true, false),
        ("script-src 'unsafe-inline'; script-src-elem 'none'", false, true),
        ("script-src 'none'; script-src-attr 'unsafe-inline'", false, true),
        ("script-src 'unsafe-inline', script-src 'self'", false, false),
    ])
    func directives(header: String, element: Bool, handler: Bool) {
        let policy: ContentSecurityPolicyList = Self.policy(header)
        #expect(policy.allows(Self.code, as: .element(nonce: "")) == element)
        #expect(policy.allows(Self.code, as: .eventHandler) == handler)
    }

    private static func policy(_ header: String) -> ContentSecurityPolicyList {
        return ContentSecurityPolicyList(header: header, page: WebURL("https://example.com/page"))
    }
}
