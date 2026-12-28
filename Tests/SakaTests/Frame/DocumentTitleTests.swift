import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DocumentTitleTests {
    // MARK: - Reading

    @Test(arguments: [
        ("<title>Hello</title>", "Hello"), ("<title>  a \n\t b  </title>", "a b"), ("<title>a\u{A0} b</title>", "a\u{A0} b"), ("<title></title>", ""), ("", ""),
        ("<title>one</title><title>two</title>", "one"),
    ])
    func theTitleIsRead(head: String, expected: String) {
        #expect(Self.evaluate("document.title", head: head) == expected)
    }

    @Test func aTitleInsideAPictureIsNotTheTitleOfThePage() {
        let body: String = "<svg><title>picture</title></svg>"
        #expect(Self.evaluate("document.title", head: "", body: body) == "")
        #expect(Self.evaluate("document.title = 'page'; document.title + document.querySelector('svg').textContent", head: "", body: body) == "pagepicture")
    }

    // MARK: - Writing

    @Test(arguments: [
        ("document.title = ' x  y '; document.title + '|' + document.querySelector('title').textContent", "x y| x  y "),
        ("document.title = 'a<b>'; document.querySelector('title').childNodes.length + document.title", "1a<b>"),
        ("document.title = ''; document.title + document.querySelector('title').childNodes.length", "0"),
        ("document.title = null; document.title", "null"),
    ])
    func theTitleIsWritten(code: String, expected: String) {
        #expect(Self.evaluate(code, head: "<title>old</title>") == expected)
    }

    @Test func aMissingTitleElementIsAddedToTheHead() {
        #expect(Self.evaluate("document.title = 'new'; document.head.lastChild.tagName + document.title", head: "<meta>") == "TITLEnew")
    }

    @Test func withoutATitleAndAHeadNothingIsWritten() {
        #expect(Self.evaluate("document.head.remove(); document.title = 'new'; document.title + document.querySelectorAll('title').length", head: "") == "0")
    }

    @Test func theTabShowsTheNewTitle() {
        let page: LayoutTestPage = Self.page(head: "<title>old</title>", body: "")
        page.frame.js.run(script: "test", code: "document.title = ' new  title '")
        #expect(page.tab.title == "new title")
    }

    // MARK: - Helpers

    private static func page(head: String, body: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><head>\(head)</head><body>\(body)</body></html>", rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }

    private static func evaluate(_ code: String, head: String, body: String = "") -> String? {
        let page: LayoutTestPage = page(head: head, body: body)
        return withExtendedLifetime(page, { page.frame.js.evaluate("(0, eval)(`\(code)`)") })
    }
}
