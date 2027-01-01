import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// UI Events §3.5.5 and §8.3.2
@Suite(.serialized)
@MainActor
struct KeyboardInputTests {
    private static let watch: String = """
        var log = [], e = {}; ['i', 'j', 't', 'f'].forEach(function (id) { e[id] = document.getElementById(id); });
        ['keydown', 'keypress', 'input', 'keyup'].forEach(function (type) { document.addEventListener(type, function (event) { log.push(type + ':' + (event.target.id || event.target.nodeName)); }); });
        function read(type, names) { document.addEventListener(type, function (event) { log.push(names.split(' ').map(function (n) { return event[n]; }).join('/')); }); }
        """

    // MARK: - The events

    @Test func typingSendsAllEventsInOrder() {
        let tab: BrowserTab = Self.open("i")
        tab.type("a")
        #expect(Self.value("[log.join(), e.i.value]", tab) == "keydown:i,keypress:i,input:i,keyup:i,a")
    }

    // UI Events §7.3
    @Test(arguments: [
        (KeyInput(key: "a", code: "KeyA"), "a/KeyA/0/65/0/65", "97/97/97"), (KeyInput(key: "A", code: "KeyA", modifiers: .shift), "A/KeyA/0/65/0/65", "65/65/65"), (KeyInput(key: "1", code: "Digit1"), "1/Digit1/0/49/0/49", "49/49/49"),
        (KeyInput(key: "!", code: "Digit1", modifiers: .shift), "!/Digit1/0/49/0/49", "33/33/33"), (KeyInput(key: " ", code: "Space"), " /Space/0/32/0/32", "32/32/32"), (KeyInput(key: "Enter", code: "Enter"), "Enter/Enter/0/13/0/13", "13/13/13"),
        (KeyInput(key: "Enter", code: "NumpadEnter"), "Enter/NumpadEnter/3/13/0/13", "13/13/13"), (KeyInput(key: "7", code: "Numpad7"), "7/Numpad7/3/103/0/103", "55/55/55"), (KeyInput(key: "/", code: "Slash"), "//Slash/0/191/0/191", "47/47/47"),
        (KeyInput(key: "é", code: "Digit2"), "é/Digit2/0/50/0/50", "233/233/233"), (KeyInput(key: "ф", code: "KeyA"), "ф/KeyA/0/65/0/65", "1092/1092/1092"), (KeyInput(key: "a", code: "KeyQ"), "a/KeyQ/0/65/0/65", "97/97/97"),
        (KeyInput(key: "å", code: "KeyA", modifiers: .option), "å/KeyA/0/65/0/65", "229/229/229"), (KeyInput(key: "👍", code: ""), "👍//0/0/0/0", "128077/128077/128077"),
        (KeyInput(key: "ArrowDown", code: "ArrowDown"), "ArrowDown/ArrowDown/0/40/0/40", ""), (KeyInput(key: "Escape", code: "Escape"), "Escape/Escape/0/27/0/27", ""), (KeyInput(key: "Backspace", code: "Backspace"), "Backspace/Backspace/0/8/0/8", ""),
        (KeyInput(key: "Shift", code: "ShiftRight", modifiers: .shift), "Shift/ShiftRight/2/16/0/16", ""), (KeyInput(key: "Meta", code: "MetaLeft", modifiers: .command), "Meta/MetaLeft/1/91/0/91", ""), (KeyInput(key: "F5", code: "F5"), "F5/F5/0/116/0/116", ""),
        (KeyInput(key: "s", code: "KeyS", modifiers: .command), "s/KeyS/0/83/0/83", ""), (KeyInput(key: "a", code: "KeyA", modifiers: .control), "a/KeyA/0/65/0/65", ""), (KeyInput(key: "Dead", code: "KeyE", modifiers: .option), "Dead/KeyE/0/69/0/69", ""),
    ])
    func aKeyHasItsNamesAndNumbers(input: KeyInput, down: String, press: String) {
        let tab: BrowserTab = Self.open(nil)
        _ = Self.value("log = []; read('keydown', 'key code location keyCode charCode which'); read('keypress', 'keyCode charCode which'); read('keyup', 'key code location keyCode charCode which')", tab)
        tab.tap(input)
        #expect(Self.value("log.filter(function (l) { return !/^key/.test(l); }).join('|')", tab) == [down, press, down].filter({ !$0.isEmpty }).joined(separator: "|"))
    }

    @Test func anEventIsARealOne() {
        let tab: BrowserTab = Self.open("i")
        _ = Self.value("var k; document.addEventListener('keydown', function (event) { k = event; })", tab)
        tab.content.pressKey(KeyInput(key: "A", code: "KeyA", modifiers: [.shift, .capsLock], isRepeat: true))
        #expect(Self.value("[k instanceof KeyboardEvent, k.isTrusted, k.bubbles, k.cancelable, k.composed, k.view === window, k.detail, k.repeat, k.isComposing]", tab) == "true,true,true,true,true,true,0,true,false")
        #expect(Self.value("[k.shiftKey, k.ctrlKey, k.altKey, k.metaKey, k.getModifierState('Shift'), k.getModifierState('CapsLock')]", tab) == "true,false,false,false,true,true")
    }

    @Test func aHeldKeyRepeatsAndIsReleasedOnce() {
        let tab: BrowserTab = Self.open("i")
        _ = Self.value("log = []; read('keydown', 'repeat')", tab)
        tab.content.pressKey(KeyInput(typing: "a"))
        for _: Int in 0..<2 { tab.content.pressKey(KeyInput(key: "a", code: "KeyA", isRepeat: true)) }
        tab.releaseKey(KeyInput(typing: "a"))
        #expect(Self.value("[log.filter(function (l) { return /true|false|keyup/.test(l); }).join(), e.i.value]", tab) == "false,true,true,keyup:i,aaa")
    }

    @Test func handlersOfThePageRun() {
        let tab: BrowserTab = Self.open("i", "<div onkeyup='log.push(event.key)'><input id=i onkeypress='log.push(event.key)'></div>")
        _ = Self.value("log = []; window.onkeydown = document.body.onkeyup = function (event) { log.push(event.type); }", tab)
        tab.type("a")
        #expect(Self.value("log.filter(function (l) { return !/:/.test(l); })", tab) == "keydown,a,a,keyup")
    }

    // MARK: - The target

    // UI Events §3.5.6.1
    @Test(arguments: [("", "BODY"), ("document.body.remove()", "HTML"), ("e.i.focus(); e.i.disabled = true", "BODY"), ("e.i.focus(); e.i.remove()", "BODY")])
    func withoutAFocusTheBodyGetsTheKey(setup: String, target: String) {
        let tab: BrowserTab = Self.open(nil)
        _ = Self.value("\(setup); ''", tab)
        tab.type("a")
        #expect(Self.value("[log, e.i.value === '']", tab) == "keydown:\(target),keypress:\(target),keyup:\(target),true")
    }

    @Test func aFrameKeepsItsKeys() async throws {
        try await IframePage.open(.sameOrigin, files: ["/inner": "<html><body><input id=q></body></html>"]) { page in
            for js: JSRuntime in [page.outer, page.inner] { js.run(script: "test", code: "var log = []; ['keydown', 'keyup'].forEach(function (type) { window.addEventListener(type, function (event) { log.push(event.target.nodeName); }); });") }
            page.inner.run(script: "test", code: "document.getElementById('q').focus()")
            page.tab.type("a")
            #expect(page.inner.evaluate("[log.join(), document.getElementById('q').value].join()") == "INPUT,INPUT,a")
            #expect(page.outer.evaluate("String(log.length)") == "0")
        }
    }

    // MARK: - Canceling

    // UI Events §4.3.4
    @Test(arguments: [("keydown", "keydown:i,keyup:i,"), ("keypress", "keydown:i,keypress:i,keyup:i,"), ("keyup", "keydown:i,keypress:i,input:i,keyup:i,a")])
    func aCanceledKeyTypesNothing(type: String, expected: String) {
        let tab: BrowserTab = Self.open("i")
        _ = Self.value("document.addEventListener('\(type)', function (event) { event.preventDefault(); })", tab)
        tab.type("a")
        #expect(Self.value("[log.join(), e.i.value]", tab) == expected)
    }

    @Test(arguments: [("", "sent"), ("keydown", ""), ("keypress", "")])
    func enterSendsTheFormUnlessItIsCanceled(type: String, expected: String) {
        let tab: BrowserTab = Self.open("i")
        _ = Self.value("var sent = ''; e.f.addEventListener('submit', function (event) { event.preventDefault(); sent += 'sent'; }); document.addEventListener('\(type)', function (event) { if (event.key === 'Enter') event.preventDefault(); })", tab)
        tab.tap("Enter")
        #expect(Self.value("sent", tab) == expected)
    }

    @Test func backspaceAsksFirstToo() {
        let tab: BrowserTab = Self.open("i")
        tab.type("ab")
        tab.tap("Backspace")
        #expect(Self.value("e.i.value", tab) == "a")
        _ = Self.value("document.addEventListener('keydown', function (event) { event.preventDefault(); })", tab)
        tab.tap("Backspace")
        #expect(Self.value("e.i.value", tab) == "a")
    }

    @Test(arguments: [KeyModifiers.command, .control])
    func aShortcutTypesNothing(modifier: KeyModifiers) {
        let tab: BrowserTab = Self.open("i")
        #expect(!tab.content.pressKey(KeyInput(key: "q", code: "KeyQ", modifiers: modifier)))
        #expect(Self.value("[log.join(), e.i.value]", tab) == "keydown:i,")
        _ = Self.value("document.addEventListener('keydown', function (event) { event.preventDefault(); })", tab)
        #expect(tab.content.pressKey(KeyInput(key: "q", code: "KeyQ", modifiers: modifier)))
    }

    // MARK: - A page that changes while a key is on its way

    @Test(arguments: [
        ("keydown", "e.i.remove()", "keydown:i,keypress:BODY,keyup:BODY", ","), ("keydown", "e.j.focus()", "keydown:i,keypress:j,input:j,keyup:j", ",a"), ("keypress", "e.i.remove()", "keydown:i,keypress:i,keyup:BODY", ","),
        ("keydown", "e.i.readOnly = true; e.i.setAttribute('readonly', '')", "keydown:i,keypress:i,keyup:i", ","), ("input", "e.i.remove()", "keydown:i,keypress:i,input:i,keyup:BODY", "a,"),
    ])
    func theNextStepLooksAgain(type: String, change: String, events: String, values: String) {
        let tab: BrowserTab = Self.open("i")
        _ = Self.value("document.addEventListener('\(type)', function () { \(change); })", tab)
        tab.type("a")
        #expect(Self.value("[log.join(), e.i.value, e.j.value].join('|')", tab) == "\(events)|\(values.replacingOccurrences(of: ",", with: "|"))")
    }

    @Test func aPageThatIsReplacedGetsNoMoreOfTheKey() async throws {
        try await ScriptedSite(files: ["/": "<html><body><input id=i></body></html>"]).open { tab in
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('i').focus(); document.addEventListener('keydown', function () { document.open(); document.write('<p>new</p><input id=n>'); document.close(); });")
            tab.type("a")
            #expect(tab.rootFrame.js.evaluate("[document.body.textContent, document.getElementById('n').value].join()") == "new,")
        }
    }

    @Test func aKeyMadeByAScriptTypesNothing() {
        let tab: BrowserTab = Self.open("i")
        #expect(Self.value("e.i.dispatchEvent(new KeyboardEvent('keydown', { key: 'a', bubbles: true })); e.i.dispatchEvent(new KeyboardEvent('keypress', { key: 'a', charCode: 97, bubbles: true })); [log.join(), e.i.value]", tab) == "keydown:i,keypress:i,")
    }

    // MARK: - Helpers

    private static func open(_ focus: String?, _ html: String = "<form id=f><input id=i><input id=j><textarea id=t></textarea></form>") -> BrowserTab {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "watch", code: watch)
        if let focus { page.frame.js.run(script: "focus", code: "e.\(focus).focus()") }
        return page.tab
    }

    private static func value(_ code: String, _ tab: BrowserTab) -> String? {
        return tab.rootFrame.js.evaluate("String((0, eval)(\(String(reflecting: code))))")
    }
}
