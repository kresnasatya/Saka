import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.22.3, the step that validates the form
@Suite(.serialized)
@MainActor
struct FormValidationTests {
    private nonisolated static let form: String = "<form id=f><input id=a value=x required><input id=b required><input id=c required><button id=go>go</button><button id=skip formnovalidate>save</button></form>"

    @Test(arguments: ["f.requestSubmit()", "go.click()", "f.requestSubmit(go)"])
    func aFormWithAnInvalidFieldIsNotSent(code: String) {
        #expect(Self.value("\(code); log.join()", Self.form) == "invalid b,invalid c,focus b")
        #expect(Self.value("b.value = c.value = 'x'; \(code); log.join()", Self.form) == "submit")
    }

    @Test(arguments: [
        ("skip.click()", FormValidationTests.form), ("f.requestSubmit(skip)", FormValidationTests.form), ("f.noValidate = true; go.click()", FormValidationTests.form), ("b.disabled = c.disabled = true; go.click()", FormValidationTests.form),
        ("f.requestSubmit()", "<form id=f><input required readonly><fieldset disabled><input required></fieldset></form>"),
    ])
    func someFormsAreSentAnyway(code: String, html: String) {
        #expect(Self.value("\(code); log.filter(function (entry) { return entry.indexOf('focus') === -1; }).join()", html) == "submit")
    }

    @Test func thePageCanShowTheProblemItself() {
        #expect(Self.value("f.addEventListener('invalid', function (e) { e.preventDefault(); }, true); f.requestSubmit(); log.join()", Self.form) == "invalid b,invalid c")
        #expect(Self.value("b.addEventListener('invalid', function (e) { e.preventDefault(); }); f.requestSubmit(); log.join()", Self.form) == "invalid b,invalid c,focus c")
    }

    @Test(arguments: ["invalid", "submit"])
    func aFormIsNotSentAgainWhileItIsBeingSent(type: String) {
        let code: String = "var count = 0; f.addEventListener('\(type)', function (e) { count += 1; if (count < 5) f.requestSubmit(); }, true); \(type == "submit" ? "f.noValidate = true;" : "c.required = false;") f.requestSubmit(); count + ''"
        #expect(Self.value(code, Self.form) == "1")
    }

    @Test func enterChecksTheFormToo() throws {
        let page: LayoutTestPage = Self.page(Self.form)
        page.frame.focusElement(page.firstElement(id: "a"))
        page.tab.tap("Enter")
        #expect(page.frame.js.evaluate("log.join()") == "focus a,invalid b,invalid c,focus b")
    }

    @Test func enterUsesTheFirstButton() throws {
        let page: LayoutTestPage = Self.page("<form id=f><input id=a required><button id=go formnovalidate>go</button></form>")
        page.frame.focusElement(page.firstElement(id: "a"))
        page.tab.tap("Enter")
        #expect(page.frame.js.evaluate("log.join() + by") == "focus a,submitgo")
    }

    // HTML §4.10.3: submit() asks nobody.
    @Test func submitChecksNothing() async throws {
        let files: [String: String] = ["/": "<form id=f action='/next'><input name=a required></form>", "/next?a=": "<p>next</p>"]
        try await ScriptedSite(files: files).open { tab in
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('f').submit()")
            try #require(await ScriptedSite.wait({ tab.url.toString().hasSuffix("/next?a=") }))
        }
    }

    @Test func theFieldIsScrolledTo() throws {
        let page: LayoutTestPage = Self.page("<form id=f><p style='height: 3000px'>x</p><input id=b required><p style='height: 3000px'>x</p></form>", rules: "p, form { display: block; }")
        #expect(page.frame.js.evaluate("f.requestSubmit(); String(window.scrollY > 1000 && document.activeElement === b)") == "true")
    }

    // MARK: - Helpers

    private static func value(_ code: String, _ html: String) -> String? {
        let page: LayoutTestPage = page(html)
        return page.frame.js.evaluate(code)
    }

    private static func page(_ html: String, rules: String = "") -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: """
            var log = [], by = ''; ['f', 'a', 'b', 'c', 'go', 'skip'].forEach(function (id) { window[id] = document.getElementById(id); });
            ['invalid', 'focus'].forEach(function (type) { document.addEventListener(type, function (e) { if (e.target.id !== 'go') log.push(type + ' ' + e.target.id); }, true); });
            document.addEventListener('submit', function (e) { e.preventDefault(); by = e.submitter ? e.submitter.id : ''; log.push('submit'); });
        """)
        return page
    }
}
