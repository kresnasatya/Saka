import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DatasetTests {
    private let html: String = #"""
        <html data-theme="light"><body>
        <p id="p" data-user-id="7" data-x="" data-a-1="n" data--b="dash" title="t">x</p><p id="plain">y</p>
        </body></html>
        """#

    // MARK: - Reading

    @Test func readsDataAttributesByTheirCamelCaseName() {
        #expect(evaluate("""
            [p.dataset.userId, p.dataset.x === '', p.dataset['a-1'], p.dataset.B, p.dataset.title === undefined,
             p.dataset['user-id'] === undefined, plain.dataset.userId === undefined, document.documentElement.dataset.theme].join('|')
        """) == "7|true|n|dash|true|true|true|light")
    }

    @Test func listsOnlyDataAttributes() {
        #expect(evaluate("""
            [Object.keys(p.dataset).join(','), Object.keys(plain.dataset).length, 'userId' in p.dataset, 'title' in p.dataset,
             p.dataset.hasOwnProperty('x'), JSON.stringify(document.documentElement.dataset)].join('|')
        """) == #"B,a-1,userId,x|0|true|false|true|{"theme":"light"}"#)
    }

    @Test func aTextNodeHasNoDataset() {
        #expect(evaluate("p.firstChild.dataset === undefined ? 'none' : 'some'") == "none")
    }

    // MARK: - Writing

    @Test func writesTheAttribute() {
        #expect(evaluate("""
            var data = p.dataset;
            data.userId = 8;
            data.newItemName = null;
            [p.getAttribute('data-user-id'), p.getAttribute('data-new-item-name'), data.newItemName, plain.hasAttribute('data-user-id')].join('|')
        """) == "8|null|null|false")
    }

    @Test func aStoredNameHidesABuiltInOne() {
        #expect(evaluate("""
            var before = typeof p.dataset.toString;
            p.dataset.toString = 'mine';
            [before, p.dataset.toString, p.getAttribute('data-to-string')].join('|')
        """) == "function|mine|mine")
    }

    @Test func deletingRemovesTheAttribute() {
        #expect(evaluate("""
            [delete p.dataset.userId, p.hasAttribute('data-user-id'), p.dataset.userId === undefined, delete p.dataset.missing,
             p.hasAttribute('data-x')].join('|')
        """) == "true|false|true|true|true")
    }

    @Test(arguments: [
        ("'user-id'", "SyntaxError"), ("'a b'", "InvalidCharacterError"), ("'a='", "InvalidCharacterError"), ("'a/'", "InvalidCharacterError"),
        ("'a>'", "InvalidCharacterError"), ("'a\\u0000'", "InvalidCharacterError"), ("'a-1'", "none"), ("''", "none"),
    ])
    func badNamesAreRefused(name: String, expected: String) {
        #expect(evaluate("""
            var error = 'none';
            try { plain.dataset[\(name)] = 'v'; } catch (e) { error = e.name; }
            [error, Object.keys(plain.dataset).length].join('|')
        """) == expected + (expected == "none" ? "|1" : "|0"))
    }

    // MARK: - removeAttribute

    @Test func removeAttributeIgnoresCaseAndMissingNames() {
        #expect(evaluate("""
            p.removeAttribute('TITLE'); p.removeAttribute('missing');
            [p.hasAttribute('title'), p.hasAttribute('data-x'), p.id].join('|')
        """) == "false|true|p")
    }

    // MARK: - Styles

    @Test func changingTheThemeRestylesThePage() throws {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "p { color: red } [data-theme=dark] p { color: blue }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        let p: ElementRef = try #require(page.firstElement(id: "p"))

        for (code, expected) in [
            ("document.documentElement.dataset.theme = 'dark'", "blue"), ("delete document.documentElement.dataset.theme", "red"),
        ] {
            page.frame.js.run(script: "theme", code: code)
            page.frame.render()
            #expect(p.style.computed.text.color == BrowserColor.parse(expected))
        }
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(
            script: "elements", code: "var p = document.getElementById('p'); var plain = document.getElementById('plain');"
        )
        return page.frame.js.evaluate(code)
    }
}
