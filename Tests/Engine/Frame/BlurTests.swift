import Testing

@testable import Engine
@testable import TestSupport

// HTML §6.6.6 "blur()"
@Suite(.serialized)
@MainActor
struct BlurTests {
    private static let setup: String = """
        var log = [], a = document.getElementById('a'), b = document.getElementById('b'); function active() { return document.activeElement.id || document.activeElement.nodeName; }
        [a, b].forEach(function (n) { ['focus', 'blur'].forEach(function (type) { n.addEventListener(type, function (event) { log.push(event.type + ':' + n.id + '/' + active()); }); }); });
        """

    @Test(arguments: [
        ("a.focus(); a.blur(); [active(), log]", "BODY,focus:a/a,blur:a/BODY"), ("a.focus(); a.blur(); a.blur(); log.length", "2"), ("a.blur(); [active(), log.length]", "BODY,0"),
        ("a.focus(); b.blur(); [active(), log]", "a,focus:a/a"), ("a.focus(); document.body.blur(); active()", "a"), ("a.focus(); b.focus(); log", "focus:a/a,blur:a/BODY,focus:b/b"),
        ("a.focus(); a.blur(); [a.matches(':focus'), a.focus(), a.matches(':focus')]", "false,,true"), ("[typeof HTMLElement.prototype.blur, a.blur.length, a.blur.name]", "function,0,blur"), ("document.createElement('input').blur(); log.length", "0"),
    ])
    func itTakesTheFocusAwayFromItsElement(code: String, expected: String) {
        #expect(Self.value(code) == expected)
    }

    @Test(arguments: [
        ("a.blur()", "BODY", "blur:a/BODY"), ("a.focus()", "a", "blur:a/BODY,focus:a/a"), ("b.focus()", "b", "blur:a/BODY,focus:b/b"), ("a.remove()", "BODY", "blur:a/BODY"),
    ])
    func aHandlerOfBlurCanChangeTheFocus(change: String, active: String, events: String) {
        #expect(Self.value("var ran = 0; a.focus(); log = []; a.addEventListener('blur', function () { if (ran++ < 5) { \(change); } }); a.blur(); [active(), log, ran]") == "\(active),\(events),1")
    }

    @Test(arguments: [("a.blur()", "b", "blur:a/BODY,focus:b/b"), ("c.focus()", "c", "blur:a/BODY"), ("b.remove()", "BODY", "blur:a/BODY"), ("b.disabled = true", "BODY", "blur:a/BODY")])
    func aHandlerCanStopTheNextFocus(change: String, active: String, events: String) {
        #expect(Self.value("var ran = 0, c = document.getElementById('c'); a.focus(); log = []; a.addEventListener('blur', function () { if (ran++ < 5) { \(change); } }); b.focus(); [active(), log, document.querySelectorAll(':focus').length]") == "\(active),\(events),\(active == "BODY" ? 0 : 1)")
    }

    private static func value(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<input id=a><input id=b><input id=c>", rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "setUp", code: setup)
        return page.frame.js.evaluate("String((0, eval)(\(String(reflecting: code))))")
    }
}
