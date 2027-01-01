import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// UI Events §4.3.4
@Suite(.serialized)
@MainActor
struct KeyActionTests {
    private static let html: String = """
        <form id=f><input id=t><button id=b type=button>b</button><button id=s>s</button><input id=n type=button value=n><input id=c type=checkbox><input id=r type=radio></form><a id=a href="#there">a</a><a id=z tabindex=0>z</a><button id=d disabled>d</button><div style="height: 3000px"></div>
        """
    private static let watch: String = """
        var log = [], e = {}, last; Array.from(document.querySelectorAll('[id]')).forEach(function (n) { e[n.id] = n; });
        document.addEventListener('click', function (event) { last = event; log.push('click:' + event.target.id); if (event.target.id === 'a') event.preventDefault(); }); document.addEventListener('submit', function (event) { event.preventDefault(); log.push('submit'); });
        function stop(type) { document.addEventListener(type, function (event) { event.preventDefault(); }); }
        """
    private static let enter: KeyInput = KeyInput(key: "Enter", code: "Enter")
    private static let space: KeyInput = KeyInput(key: " ", code: "Space")

    // MARK: - Scrolling and Tab

    @Test func arrowsScrollUnlessThePageStopsThem() {
        let tab: BrowserTab = Self.open(nil)
        #expect(tab.content.pressKey(KeyInput(key: "ArrowDown", code: "ArrowDown")))
        #expect(tab.rootFrame.state.runtime.animation.tween != nil)

        let stopped: BrowserTab = Self.open(nil)
        _ = Self.value("stop('keydown')", stopped)
        #expect(stopped.content.pressKey(KeyInput(key: "ArrowDown", code: "ArrowDown")))
        #expect(stopped.rootFrame.state.runtime.animation.tween == nil)
    }

    @Test func tabMovesTheFocusAndSaysWhenItEnds() {
        let tab: BrowserTab = Self.open(nil)
        let key: KeyInput = KeyInput(key: "Tab", code: "Tab")
        var order: [String] = []
        while order.count < 20, tab.content.pressKey(key) { order.append(Self.value("document.activeElement.id", tab) ?? "?") }
        #expect(order == ["t", "b", "s", "n", "c", "r", "a", "z"])
        _ = Self.value("e.t.focus(); stop('keydown')", tab)
        #expect(tab.content.pressKey(key))
        #expect(Self.value("document.activeElement.id", tab) == "t")
    }

    @Test func shiftAndTabGoBack() {
        let tab: BrowserTab = Self.open(nil)
        let back: KeyInput = KeyInput(key: "Tab", code: "Tab", modifiers: .shift)
        var order: [String] = []
        while order.count < 20, tab.content.pressKey(back) { order.append(Self.value("document.activeElement.id", tab) ?? "?") }
        #expect(order == ["z", "a", "r", "c", "n", "s", "b", "t"])
        #expect(Self.value("document.activeElement.nodeName", tab) == "BODY")
        _ = Self.value("e.s.focus()", tab)
        tab.content.pressKey(KeyInput(key: "Tab", code: "Tab"))
        tab.content.pressKey(back)
        #expect(Self.value("document.activeElement.id", tab) == "s")
    }

    @Test func shiftAndTabGoThroughAFrame() async throws {
        let html: String = "<html><body><input id=x><iframe src='/inner'></iframe><input id=y></body></html>"
        try await ScriptedSite(files: ["/": html, "/inner": "<html><body><input id=p><input id=q></body></html>"]).open { tab in
            try #require(await ScriptedSite.wait({ tab.allFrames.count == 2 && !tab.isLoading && tab.allFrames.allSatisfy({ $0.loaded }) }))
            tab.browser?.advanceFrame()
            var order: [String] = []
            while order.count < 20, tab.content.pressKey(KeyInput(key: "Tab", code: "Tab", modifiers: .shift)) { order.append(tab.focus?.attributes["id"] ?? "?") }
            #expect(order == ["y", "q", "p", "x"])
        }
    }

    @Test(arguments: ["Escape", "F5", "Home", "ArrowLeft", "Shift"])
    func otherKeysDoNothingButReachThePage(key: String) {
        let tab: BrowserTab = Self.open("t")
        _ = Self.value("['keydown', 'keypress', 'keyup'].forEach(function (type) { document.addEventListener(type, function (event) { log.push(type + event.key); }); })", tab)
        #expect(!tab.content.pressKey(KeyInput(key: key, code: key)))
        tab.releaseKey(KeyInput(key: key, code: key))
        #expect(Self.value("[log.join(), e.t.value]", tab) == "keydown\(key),keyup\(key),")
    }

    // MARK: - Enter and Space

    @Test(arguments: [
        ("b", "click:b", "click:b"), ("n", "click:n", "click:n"), ("s", "click:s,submit", "click:s,submit"), ("a", "click:a", ""), ("z", "", ""),
        ("c", "submit", "click:c"), ("r", "submit", "click:r"), ("t", "submit", ""), ("d", "", ""),
    ])
    func eachElementHasItsKeys(id: String, onEnter: String, onSpace: String) {
        for (key, expected) in [(Self.enter, onEnter), (Self.space, onSpace)] {
            let tab: BrowserTab = Self.open(id)
            tab.tap(key)
            #expect(Self.value("log.join()", tab) == expected)
        }
    }

    @Test func enterClicksAtOnceAndSpaceAtTheRelease() {
        let tab: BrowserTab = Self.open("b")
        tab.content.pressKey(Self.enter)
        #expect(Self.value("log.join()", tab) == "click:b")
        tab.releaseKey(Self.enter)
        tab.content.pressKey(Self.space)
        #expect(Self.value("log.join()", tab) == "click:b")
        tab.releaseKey(Self.space)
        #expect(Self.value("log.join()", tab) == "click:b,click:b")
    }

    @Test func aHeldKeyClicksOnce() {
        let tab: BrowserTab = Self.open("b")
        for key: KeyInput in [Self.enter, Self.space] {
            _ = Self.value("log = []", tab)
            tab.content.pressKey(key)
            for _: Int in 0..<3 { tab.content.pressKey(KeyInput(key: key.key, code: key.code, isRepeat: true)) }
            tab.releaseKey(key)
            #expect(Self.value("log.join()", tab) == "click:b")
        }
    }

    @Test func aClickFromTheKeyboardHasNoMouse() {
        let tab: BrowserTab = Self.open("b")
        tab.tap(Self.enter)
        #expect(Self.value("[last.isTrusted, last.detail, last.clientX, last.pointerId, last.pointerType === '', last instanceof PointerEvent]", tab) == "true,0,0,-1,true,true")
    }

    @Test func spaceChecksABox() {
        let tab: BrowserTab = Self.open("c")
        tab.tap(Self.space)
        #expect(Self.value("e.c.checked", tab) == "true")
        tab.tap(Self.space)
        #expect(Self.value("e.c.checked", tab) == "false")
    }

    @Test(arguments: [("Enter", "keydown"), ("Enter", "keypress"), (" ", "keydown"), (" ", "keypress"), (" ", "keyup")])
    func aCanceledKeyClicksNothing(key: String, type: String) {
        let tab: BrowserTab = Self.open("b")
        _ = Self.value("stop('\(type)')", tab)
        tab.tap(KeyInput(key: key, code: ""))
        #expect(Self.value("log.join()", tab) == "")
    }

    @Test(arguments: ["e.t.focus()", "e.b.remove()", "e.b.disabled = true", "e.n.focus()"])
    func spaceThatWasPressedElsewhereClicksNothing(change: String) {
        let tab: BrowserTab = Self.open("b")
        tab.content.pressKey(Self.space)
        _ = Self.value("\(change); ''", tab)
        tab.releaseKey(Self.space)
        #expect(Self.value("[log.join(), e.t.value]", tab) == ",")
    }

    @Test func aReleaseWithoutAPressClicksNothing() {
        let tab: BrowserTab = Self.open("b")
        tab.releaseKey(Self.space)
        #expect(Self.value("log.join()", tab) == "")
    }

    @Test func aHeldKeyIsForgottenWhenTheWindowLosesTheFocus() async throws {
        try await ScriptedSite(files: ["/": "<html><body>\(Self.html)</body></html>"]).open { tab in
            tab.rootFrame.js.run(script: "watch", code: Self.watch + "e.b.focus();")
            tab.content.pressKey(Self.space)
            tab.browser?.hasSystemFocus = false
            tab.browser?.hasSystemFocus = true
            tab.releaseKey(Self.space)
            #expect(Self.value("log.join()", tab) == "")
            tab.tap(Self.space)
            #expect(Self.value("log.join()", tab) == "click:b")
        }
    }

    // MARK: - Helpers

    private static func open(_ focus: String?) -> BrowserTab {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "div, form { display: block }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "watch", code: watch)
        if let focus { page.frame.js.run(script: "focus", code: "e.\(focus).focus()") }
        return page.tab
    }

    private static func value(_ code: String, _ tab: BrowserTab) -> String? {
        return tab.rootFrame.js.evaluate("String((0, eval)(\(String(reflecting: code))))")
    }
}
