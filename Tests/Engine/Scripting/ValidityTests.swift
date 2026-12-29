import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.10.21
@Suite(.serialized)
@MainActor
struct ValidityTests {
    private static let setup: String = """
        var t = document.getElementById('t');
        function problems(e) { var found = []; for (var name in e.validity) { if (e.validity[name] === true) found.push(name); } return found.sort().join(); }
        """

    // MARK: - Problems

    @Test(arguments: [
        ("<input id=t required>", "valueMissing"), ("<input id=t required value=a>", "valid"), ("<input id=t>", "valid"), ("<input id=t required readonly>", "valid"), ("<input id=t type=range required>", "valid"),
        ("<textarea id=t required></textarea>", "valueMissing"), ("<textarea id=t required>a</textarea>", "valid"), ("<input id=t type=checkbox required>", "valueMissing"), ("<input id=t type=checkbox required checked>", "valid"),
        ("<input id=t type=file required>", "valueMissing"), ("<input id=t type=radio name=r><input type=radio name=r required>", "valueMissing"), ("<input id=t type=radio name=r required><input type=radio name=r checked>", "valid"),
        ("<input id=t type=radio name=r required><input type=radio name=q checked>", "valueMissing"), ("<select id=t required><option value=''>pick</option><option>a</option></select>", "valueMissing"),
        ("<select id=t required><option value=''>pick</option><option selected>a</option></select>", "valid"), ("<select id=t required></select>", "valueMissing"), ("<select id=t required><optgroup><option value=''>x</option></optgroup></select>", "valid"),
        ("<select id=t required size=2><option value='' selected>x</option></select>", "valid"),
    ])
    func aRequiredFieldNeedsAValue(html: String, expected: String) {
        #expect(Self.value("problems(t)", html) == expected)
    }

    @Test(arguments: [
        ("a@b", true), ("a.b+c@d-e.example", true), (" a@b ", true), ("a", false), ("a@", false), ("@b", false), ("a@b@c", false), ("a@-b", false), ("a@b-.c", false), ("a@b..c", false), ("a b@c", false), ("a@b_c", false), ("é@b", false),
        ("a@\(String(repeating: "b", count: 63))", true), ("a@\(String(repeating: "b", count: 64))", false),
    ])
    func emailAddresses(value: String, isValid: Bool) {
        #expect(Self.value("problems(t)", "<input id=t type=email value='\(value)'>") == (isValid ? "valid" : "typeMismatch"))
    }

    @Test(arguments: [("a@b, c@d", "valid"), ("a@b,", "typeMismatch"), ("a@b,c", "typeMismatch"), ("", "valid")])
    func listsOfEmailAddresses(value: String, expected: String) {
        #expect(Self.value("problems(t)", "<input id=t type=email multiple value='\(value)'>") == expected)
    }

    @Test(arguments: [("https://a.example/x", true), ("http://a.example", true), (" https://a.example ", true), ("mailto:a@b", true), ("a.example", false), ("/x", false), ("https://", false), ("tel:1 2", false), ("a b", false)])
    func webAddresses(value: String, isValid: Bool) {
        #expect(Self.value("problems(t)", "<input id=t type=url value='\(value)'>") == (isValid ? "valid" : "typeMismatch"))
    }

    // HTML §4.10.5.3.6
    @Test(arguments: [
        ("[0-9]{3}", "123", "valid"), ("[0-9]{3}", "1234", "patternMismatch"), ("a|b", "ab", "patternMismatch"), ("a|b", "b", "valid"), ("[0-9]{3}", "", "valid"), ("(", "x", "valid"), ("a)(b", "x", "valid"), ("\\\\p{L}+", "é", "valid"),
        ("[[a-z]--b]+", "ab", "patternMismatch"),
    ])
    func patternsCoverTheWholeValue(pattern: String, value: String, expected: String) {
        #expect(Self.value("t.pattern = '\(pattern)'; t.value = '\(value)'; problems(t)", "<input id=t>") == expected)
    }

    @Test func aPatternIsForFieldsWithText() {
        #expect(Self.value("[problems(t), problems(i)].join()", "<input id=t type=number pattern=a value=1><input id=i type=email multiple pattern='.@b' value='a@b, c@b'>", more: "var i = document.getElementById('i');") == "valid,valid")
    }

    @Test(arguments: [
        ("type=number min=2 max=4 value=1", "rangeUnderflow"), ("type=number min=2 max=4 value=5", "rangeOverflow"), ("type=number min=2 max=4 value=3", "valid"), ("type=number min=5 max=1 value=3", "rangeOverflow,rangeUnderflow"),
        ("type=number min=x value=-3", "valid"), ("type=number min=0 value=0.5", "stepMismatch"), ("type=number min=0 step=0.1 value=0.3", "valid"), ("type=number min=0 step=0.1 value=1000000000.1", "valid"), ("type=number min=0 step=any value=0.123", "valid"),
        ("type=number min=0 step=-1 value=1.5", "stepMismatch"), ("type=number min=0.5 value=1.5", "valid"), ("type=number value=1.5", "valid"), ("type=number value=1e2 max=99", "rangeOverflow"), ("type=number required value=abc", "valueMissing"),
        ("type=date min=2024-02-29 value=2024-02-28", "rangeUnderflow"), ("type=date min=2024-01-01 step=7 value=2024-01-09", "stepMismatch"), ("type=date max=2024-12-31 value=2025-01-01", "rangeOverflow"),
        ("type=month min=2024-01 value=2023-12", "rangeUnderflow"), ("type=week max=2020-W53 value=2021-W01", "rangeOverflow"), ("type=time min=09:00 max=17:00 value=08:59", "rangeUnderflow"), ("type=time min=09:00 value=09:00:30", "stepMismatch"),
        ("type=time min=22:00 max=06:00 value=23:00", "valid"), ("type=time min=22:00 max=06:00 value=12:00", "rangeOverflow,rangeUnderflow"), ("type=datetime-local min=2024-01-01T10:00 value='2024-01-01 09:59'", "rangeUnderflow"),
        ("type=range min=1 max=2 value=5", "valid"), ("type=text min=5 value=1", "valid"),
    ])
    func numbersStayInTheirRange(attributes: String, expected: String) {
        #expect(Self.value("problems(t)", "<input id=t \(attributes)>") == expected)
    }

    // HTML §4.10.5.3.8: the step base is the value of the page, not the one a script sets.
    @Test func stepsStartAtTheValueOfThePage() {
        #expect(Self.value("t.value = 4; var a = problems(t); t.value = 3.5; [a, problems(t)].join()", "<input id=t type=number step=2 value=1.5>") == "stepMismatch,valid")
    }

    // MARK: - What the user typed

    @Test func onlyTypedTextCanBeTooShortOrTooLong() throws {
        for html: String in ["<input id=t minlength=3 maxlength=5>", "<textarea id=t minlength=3 maxlength=5></textarea>"] {
            let page: LayoutTestPage = Self.page(html)
            #expect(page.frame.js.evaluate("t.value = 'a'; problems(t)") == "valid")
            page.frame.focusElement(page.firstElement(id: "t"))
            page.tab.keypress("b")
            #expect(page.frame.js.evaluate("problems(t)") == "tooShort")
            page.tab.keypress("c")
            #expect(page.frame.js.evaluate("problems(t)") == "valid")
            #expect(page.frame.js.evaluate("t.value = 'abcdefgh'; problems(t)") == "valid")
            page.tab.deleteBackward()
            #expect(page.frame.js.evaluate("problems(t)") == "tooLong")
        }
    }

    @Test func typedTextThatIsNoNumberIsBadInput() throws {
        let page: LayoutTestPage = Self.page("<input id=t type=number>")
        page.frame.focusElement(page.firstElement(id: "t"))
        for key: String in ["1", "x"] { page.tab.keypress(key) }
        #expect(page.frame.js.evaluate("problems(t)") == "badInput")
        page.tab.deleteBackward()
        #expect(page.frame.js.evaluate("problems(t)") == "valid")
    }

    // MARK: - Fields that are not checked

    @Test(arguments: [
        ("<input id=t required disabled>", false), ("<input id=t required readonly>", false), ("<textarea id=t readonly></textarea>", false), ("<input id=t type=hidden required>", false), ("<input id=t type=button>", false),
        ("<input id=t type=reset>", false), ("<input id=t type=submit>", true), ("<button id=t></button>", true), ("<button id=t type=button></button>", false), ("<button id=t type=reset></button>", false), ("<output id=t></output>", false),
        ("<fieldset id=t></fieldset>", false), ("<object id=t></object>", false), ("<fieldset disabled><input id=t></fieldset>", false), ("<datalist><input id=t></datalist>", false), ("<select id=t></select>", true), ("<input id=t>", true),
    ])
    func someFieldsAreLeftOut(html: String, isChecked: Bool) {
        let code: String = "t.setCustomValidity('no'); [t.willValidate, t.checkValidity(), t.reportValidity(), t.validationMessage, t.validity.customError].join()"
        #expect(Self.value(code, html) == (isChecked ? "true,false,false,no,true" : "false,true,true,,true"))
    }

    // MARK: - The interface

    @Test(arguments: [
        ("t.validity === t.validity && t.validity instanceof ValidityState", "true"), ("var v = t.validity; t.value = 'a'; [v.valid, (t.value = '', v.valid)].join()", "true,false"),
        ("try { new ValidityState(); } catch (error) { error.name; }", "TypeError"), ("try { t.setCustomValidity(); } catch (error) { error.name; }", "TypeError"),
        ("t.value = 'a'; t.setCustomValidity('a\\r\\nb'); [t.validationMessage === 'a\\nb', problems(t), (t.setCustomValidity(''), problems(t))].join()", "true,customError,valid"),
        ("[t.validationMessage.length > 0, (t.value = 'a', t.validationMessage)].join()", "true,"), ("t.setCustomValidity('x'); var c = t.cloneNode(true); c.validity.customError + ''", "false"),
        ("Object.keys(ValidityState.prototype).length + ''", "11"), ("'valid' in ValidityState.prototype", "true"),
    ])
    func theInterface(code: String, expected: String) {
        #expect(Self.value("String(\(code.contains(";") ? "eval(\"\(code.replacing("\\", with: "\\\\").replacing("\"", with: "\\\""))\")" : code))", "<input id=t required>") == expected)
    }

    @Test func aFieldAnnouncesItsProblem() {
        let code: String = """
            var log = []; t.addEventListener('invalid', function (e) { log.push(e.bubbles, e.cancelable, e.isTrusted); }); document.addEventListener('invalid', function () { log.push('bubbled'); });
            log.push(t.checkValidity()); t.value = 'a'; log.push(t.checkValidity(), t.validity.valid); log.join()
            """
        #expect(Self.value(code, "<input id=t required>") == "false,true,true,false,true,true")
    }

    @Test func aReportShowsTheFieldUnlessThePageDoes() {
        let html: String = "<form id=f><input value=a><input id=t required><input id=u required></form>"
        #expect(Self.value("[f.checkValidity(), document.activeElement.id].join()", html, more: Self.names) == "false,")
        #expect(Self.value("[t.reportValidity(), document.activeElement.id].join()", html, more: Self.names) == "false,t")
        #expect(Self.value("[f.reportValidity(), document.activeElement.id].join()", html, more: Self.names) == "false,t")
        #expect(Self.value("t.oninvalid = function () { return false; }; [f.reportValidity(), document.activeElement.id].join()", html, more: Self.names) == "false,u")
        #expect(Self.value("t.value = u.value = 'a'; [f.reportValidity(), f.checkValidity(), document.activeElement.id].join()", html, more: Self.names) == "true,true,")
    }

    // MARK: - Helpers

    private static let names: String = "var f = document.getElementById('f'), u = document.getElementById('u');"

    private static func page(_ html: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: setup)
        return page
    }

    private static func value(_ code: String, _ html: String, more: String = "") -> String? {
        let page: LayoutTestPage = Self.page(html)
        page.frame.js.run(script: "more", code: more)
        return page.frame.js.evaluate(code)
    }
}
