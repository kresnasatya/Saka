import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DocumentModeTests {
    private static func evaluate(_ doctype: String, _ script: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "\(doctype)<html><body>x</body></html>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        return withExtendedLifetime(page, { js.evaluate(script) })
    }

    // DOM §4.5 and HTML §13.2.6.4.1
    @Test(arguments: [
        ("<!DOCTYPE html>", "CSS1Compat"), ("", "BackCompat"), ("<!DOCTYPE svg>", "BackCompat"), ("<!DOCTYPE html PUBLIC '-//W3C//DTD HTML 3.2 Final//EN'>", "BackCompat"),
        ("<!DOCTYPE html PUBLIC '-//W3C//DTD XHTML 1.0 Transitional//EN' 'http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd'>", "CSS1Compat"), ("<!DOCTYPE html PUBLIC '-//W3C//DTD HTML 4.01 Transitional//EN'>", "BackCompat"),
    ])
    func scriptsCanAskForTheMode(doctype: String, expected: String) {
        #expect(Self.evaluate(doctype, "document.compatMode") == expected)
    }

    @Test(arguments: [
        ("new DOMParser().parseFromString('<p>x', 'text/html').compatMode", "BackCompat"), ("new DOMParser().parseFromString('<!DOCTYPE html><p>x', 'text/html').compatMode", "CSS1Compat"),
        ("document.implementation.createHTMLDocument('x').compatMode", "CSS1Compat"),
    ])
    func otherDocumentsHaveTheirOwnMode(script: String, expected: String) {
        #expect(Self.evaluate("", script) == expected)
    }
}
