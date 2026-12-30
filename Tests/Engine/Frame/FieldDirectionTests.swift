import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.19.2 and §3.2.6.4
@Suite(.serialized)
@MainActor
struct FieldDirectionTests {
    private nonisolated static let hebrew: String = "\u{05E9}\u{05DC}"

    @Test(arguments: [
        ("<input name=a dirname=d>", "ltr"), ("<input name=a dirname=d dir=rtl>", "rtl"), ("<input name=a dirname=d dir=RTL>", "rtl"), ("<input name=a dirname=d dir=no>", "ltr"),
        ("<div dir=rtl><input name=a dirname=d></div>", "rtl"), ("<div dir=rtl><p dir=ltr><input name=a dirname=d></p></div>", "ltr"),
        ("<div dir=rtl><input type=tel name=a dirname=d></div>", "ltr"), ("<div dir=rtl><textarea name=a dirname=d></textarea></div>", "rtl"),
    ])
    func theDirectionComesFromTheAttributeOrTheParent(markup: String, expected: String) {
        #expect(entries(markup)?.hasSuffix("&d=" + expected) == true)
    }

    @Test(arguments: [
        ("<input name=a dirname=d dir=auto value='1 \(hebrew) x'>", "rtl"), ("<input name=a dirname=d dir=auto value='x \(hebrew)'>", "ltr"), ("<div dir=rtl><input name=a dirname=d dir=auto></div>", "ltr"),
        ("<textarea name=a dirname=d dir=auto>\(hebrew)</textarea>", "rtl"), ("<div dir=auto>\(hebrew)<input name=a dirname=d></div>", "rtl"), ("<div dir=rtl><bdi><input name=a dirname=d></bdi></div>", "ltr"),
        ("<div dir=auto><bdi>\(hebrew)</bdi><b dir=rtl>\(hebrew)</b><textarea>\(hebrew)</textarea><i>x</i><input name=a dirname=d></div>", "ltr"),
    ])
    func autoLooksAtTheText(markup: String, expected: String) {
        #expect(entries(markup)?.hasSuffix("&d=" + expected) == true)
    }

    @Test(arguments: [
        ("<input name=a dirname=''>", "a="), ("<input name=a>", "a="), ("<input dirname=d>", ""), ("<input name=a dirname=d disabled>", ""), ("<input type=hidden name=a dirname=d>", "a=&d=ltr"),
        ("<input type=number name=a dirname=d>", "a="), ("<input type=checkbox checked name=a dirname=d>", "a=on"), ("<input type=submit name=a dirname=d>", ""), ("<input type=nonsense name=a dirname=d>", "a=&d=ltr"),
        ("<input name=a dirname=d value=1><input name=b value=2>", "a=1&d=ltr&b=2"), ("<select name=a dirname=d><option>x</select>", "a=x"),
    ])
    func onlyFieldsWithTextSendIt(markup: String, expected: String) {
        #expect(entries(markup) == expected)
    }

    @Test func theButtonThatSendsTheFormSendsItToo() {
        #expect(entries("<input type=submit id=go name=a dirname=d value=x>", submitter: "document.getElementById('go')") == "a=x&d=ltr")
    }

    @Test func aFieldInAShadowTreeAsksTheHost() {
        #expect(entries("<div id=host dir=rtl></div>", form: "document.getElementById('host').attachShadow({ mode: 'open' })", inner: "<form><input name=a dirname=d></form>") == "a=&d=rtl")
    }

    private func entries(_ markup: String, submitter: String = "undefined") -> String? {
        return evaluate("<form>\(markup)</form>", "new URLSearchParams(new FormData(document.querySelector('form'), \(submitter))).toString()")
    }

    private func entries(_ markup: String, form tree: String, inner: String) -> String? {
        return evaluate(markup, "var tree = \(tree); tree.innerHTML = '\(inner)'; new URLSearchParams(new FormData(tree.querySelector('form'))).toString()")
    }

    private func evaluate(_ html: String, _ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        return withExtendedLifetime(page, { () -> String? in
            let js: JSRuntime = JSRuntime(frame: page.frame)
            page.frame.setJSRuntime(js)
            return js.evaluate(code)
        })
    }
}
