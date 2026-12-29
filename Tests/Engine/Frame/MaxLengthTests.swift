import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.19.3
@Suite(.serialized)
@MainActor
struct MaxLengthTests {
    @Test(arguments: [
        ("<input id=t maxlength=3>", "abcd", "abc"), ("<input id=t type=email maxlength=2>", "abc", "ab"), ("<input id=t type=number maxlength=2>", "123", "123"), ("<input id=t maxlength=0>", "a", ""),
        ("<input id=t maxlength=x>", "abcd", "abcd"), ("<input id=t maxlength=-1>", "ab", "ab"), ("<input id=t maxlength=3 value=abcde>", "x", "abcde"), ("<input id=t maxlength=3>", "a👍b", "a👍"),
        ("<input id=t maxlength=2>", "a👍b", "ab"), ("<textarea id=t maxlength=3></textarea>", "abcd", "abc"), ("<textarea id=t maxlength=3>\r\n\r\na</textarea>", "bc", "\nab"),
    ])
    func typingStopsAtTheLimit(html: String, keys: String, value: String) throws {
        let page: LayoutTestPage = try Self.page(html)
        for key: Character in keys { page.tab.keypress(String(key)) }
        #expect(page.frame.js.evaluate("t.value") == value)
    }

    @Test func enterStopsToo() throws {
        let page: LayoutTestPage = try Self.page("<textarea id=t maxlength=1></textarea>")
        page.tab.enterKey()
        page.tab.enterKey()
        #expect(page.frame.js.evaluate("t.textLength + '|' + count") == "1|1")
    }

    @Test func aTooLongTextCanStillGetShorter() throws {
        let page: LayoutTestPage = try Self.page("<input id=t maxlength=3>")
        #expect(page.frame.js.evaluate("t.value = 'abcdef'; t.value") == "abcdef")
        page.tab.keypress("x")
        page.tab.deleteBackward()
        #expect(page.frame.js.evaluate("t.value + count") == "abcde1")
    }

    private static func page(_ html: String) throws -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: "var t = document.getElementById('t'), count = 0; t.addEventListener('input', function () { count += 1; });")
        page.frame.focusElement(try #require(page.firstElement(id: "t")))
        return page
    }
}
