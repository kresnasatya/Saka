import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct CreateElementNSTests {
    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body><p>x</p></body></html>", rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page.frame.js.evaluate("var svg = 'http://www.w3.org/2000/svg'; " + code)
    }

    @Test(arguments: [("svg, 'svg'", "svg"), ("svg, 's:rect'", "rect"), ("null, 'p'", "p"), ("'', 'p'", "p")])
    func theElementCanBeAddedToThePage(arguments: String, tag: String) {
        #expect(evaluate("""
            var node = document.createElementNS(\(arguments));
            node.setAttribute('id', 'made');
            document.body.appendChild(node);
            Array.from(document.getElementsByTagName('\(tag)')).pop().getAttribute('id')
        """) == "made")
    }

    @Test(arguments: [
        ("svg, ''", "InvalidCharacterError"), ("svg, 'a b'", "InvalidCharacterError"), ("svg, '1a'", "InvalidCharacterError"),
        ("svg, 'a>'", "InvalidCharacterError"), ("svg, ':a'", "InvalidCharacterError"), ("svg, 's:'", "InvalidCharacterError"),
        ("null, 's:rect'", "NamespaceError"), ("'', 's:rect'", "NamespaceError"), ("svg", "TypeError"), ("", "TypeError"),
    ])
    func refuses(arguments: String, expected: String) {
        #expect(evaluate("var name = 'none'; try { document.createElementNS(\(arguments)); } catch (e) { name = e.name; } name") == expected)
    }
}
