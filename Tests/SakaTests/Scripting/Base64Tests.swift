import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct Base64Tests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    // MARK: - btoa

    @Test(arguments: [
        ("''", ""), ("'a'", "YQ=="), ("'ab'", "YWI="), ("'abc'", "YWJj"), ("'\\u00ff\\u00fe\\u0000'", "//4A"), ("'\\u00fb\\u00f0'", "+/A="),
        ("null", "bnVsbA=="), ("12", "MTI="),
    ])
    func encodes(argument: String, expected: String) {
        #expect(evaluate("btoa(\(argument))") == expected)
    }

    // MARK: - atob

    @Test(arguments: [
        ("''", ""), ("'YQ=='", "97"), ("'YQ'", "97"), ("'YR'", "97"), ("'YWI='", "97,98"), ("'YWI'", "97,98"), ("'YWJj'", "97,98,99"),
        ("'//4A'", "255,254,0"), ("' Y W\\t\\n\\f\\rJj '", "97,98,99"), ("null", "158,233,101"),
    ])
    func decodes(argument: String, expected: String) {
        #expect(evaluate("atob(\(argument)).split('').map(function (c) { return c.charCodeAt(0); }).join(',')") == expected)
    }

    @Test func everyByteSurvivesTheRoundTrip() {
        #expect(evaluate("""
            var bytes = '';
            for (var i = 0; i < 256; i++) bytes += String.fromCharCode(i);
            String(atob(btoa(bytes)) === bytes && window.atob === atob)
        """) == "true")
    }

    // MARK: - Refused input

    @Test(arguments: [
        "btoa('\\u0100')", "btoa('\\ud83d\\ude00')", "atob('Y')", "atob('YWJjZ')", "atob('YQ=')", "atob('=')", "atob('====')", "atob('YQ===')",
        "atob('Y=Q=')", "atob('YW-_')", "atob('YQ\\u00a0==')", "atob('\\u0100AAA')", "atob(undefined)",
    ])
    func refuses(call: String) {
        #expect(evaluate("var name = 'none'; try { \(call); } catch (e) { name = e.name; } name") == "InvalidCharacterError")
    }

    @Test(arguments: ["atob()", "btoa()"])
    func needsAnArgument(call: String) {
        #expect(evaluate("var name = 'none'; try { \(call); } catch (e) { name = e.name; } name") == "TypeError")
    }

    private func evaluate(_ code: String) -> String? {
        return Self.js.evaluate(code)
    }
}
