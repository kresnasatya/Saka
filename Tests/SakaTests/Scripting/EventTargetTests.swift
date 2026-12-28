import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct EventTargetTests {
    private static let setUp: String = """
        var log = [];
        var box = document.getElementById('box'), p = document.getElementById('p');
        function note(name) { return function (event) { log.push(name + event.eventPhase); }; }
        function nameOf(call) { try { call(); return 'none'; } catch (error) { return error.name; } }

        """

    // MARK: - Listeners

    @Test(arguments: [
        ("p.addEventListener('x', note('a')); p.removeEventListener('x', note('a'));", "a2"),
        ("var f = note('a'); p.addEventListener('x', f); p.addEventListener('x', f);", "a2"),
        ("var f = note('a'); p.addEventListener('x', f); p.addEventListener('x', f, true);", "a2,a2"),
        ("var f = note('a'); p.addEventListener('x', f); p.removeEventListener('x', f, true);", "a2"),
        ("var f = note('a'); p.addEventListener('x', f); p.removeEventListener('x', f);", ""),
        ("p.addEventListener('x', null);", ""),
        ("p.addEventListener('x', { handleEvent: function (event) { log.push(event.type + (this.handleEvent ? 1 : 0)); } });", "x1"),
        ("p.addEventListener('x', function () { throw new Error('expected by EventTargetTests'); }); p.addEventListener('x', note('b'));", "b2"),
        ("var late = note('late'); p.addEventListener('x', function () { p.removeEventListener('x', late); }); p.addEventListener('x', late);", ""),
        ("p.addEventListener('x', function () { p.addEventListener('x', note('new')); });", ""),
    ])
    func listenersRunOnceEachInOrder(code: String, expected: String) {
        #expect(result(code + "p.dispatchEvent(new Event('x')); log.join()") == expected)
    }

    @Test func aOnceListenerRunsOnce() {
        #expect(result("p.addEventListener('x', note('a'), { once: true }); p.dispatchEvent(new Event('x')); p.dispatchEvent(new Event('x')); log.join()") == "a2")
    }

    @Test(arguments: ["document", "window", "new EventTarget()", "new XMLHttpRequest()"])
    func everyTargetHasTheSameFunctions(target: String) {
        #expect(result("""
            var target = \(target), f = function (event) { log.push(event.target === target, event.currentTarget === target, this === target); };
            target.addEventListener('x', f);
            target.dispatchEvent(new Event('x'));
            target.removeEventListener('x', f);
            target.dispatchEvent(new Event('x'));
            log.join()
        """) == "true,true,true")
    }

    @Test func theWindowFunctionsWorkWithoutNamingTheWindow() {
        #expect(result("addEventListener('x', note('a')); dispatchEvent(new Event('x')); log.join()") == "a2")
    }

    // MARK: - The path

    @Test(arguments: [("{ bubbles: true }", "window1,box1,p2,box3,document3,window3"), ("{}", "window1,box1,p2")])
    func anEventGoesDownToItsTargetAndBubblesUpOnlyWhenAsked(options: String, expected: String) {
        #expect(result("""
            [['box', box], ['p', p], ['document', document], ['window', window]].forEach(function (pair) {
              pair[1].addEventListener('x', note(pair[0]));
            });
            window.addEventListener('x', note('window'), true);
            box.addEventListener('x', note('box'), { capture: true });
            p.dispatchEvent(new Event('x', \(options)));
            log.join()
        """) == expected)
    }

    @Test func anElementOutsideThePageDoesNotReachTheDocument() {
        #expect(result("""
            var outer = document.createElement('div'), inner = document.createElement('p');
            outer.appendChild(inner);
            outer.addEventListener('x', note('outer'));
            document.addEventListener('x', note('document'));
            inner.dispatchEvent(new Event('x', { bubbles: true }));
            log.join()
        """) == "outer3")
    }

    @Test(arguments: [("stopPropagation", "one,two"), ("stopImmediatePropagation", "one")])
    func stoppingEndsTheEvent(method: String, expected: String) {
        #expect(result("""
            p.addEventListener('x', function (event) { log.push('one'); event.\(method)(); });
            p.addEventListener('x', function () { log.push('two'); });
            box.addEventListener('x', function () { log.push('box'); });
            p.dispatchEvent(new Event('x', { bubbles: true }));
            log.join()
        """) == expected)
    }

    // MARK: - Events

    @Test(arguments: [
        ("{ cancelable: true }", "{}", "true,false"), ("{}", "{}", "false,true"), ("{ cancelable: true }", "{ passive: true }", "false,true"),
    ])
    func onlyACancelableEventCanBePrevented(event: String, listener: String, expected: String) {
        #expect(result("""
            var x = new Event('x', \(event));
            p.addEventListener('x', function (event) { event.preventDefault(); }, \(listener));
            var goesOn = p.dispatchEvent(x);
            [x.defaultPrevented, goesOn].join()
        """) == expected)
    }

    @Test func aScriptCannotMakeATrustedEventOrChangeItsTarget() {
        #expect(result("""
            var x = new Event('x', { isTrusted: true });
            x.isTrusted = true; x.target = 5; x.type = 'y';
            [x.isTrusted, x.target, x.type, x.bubbles, x.cancelable, x.eventPhase, x.timeStamp <= performance.now()].join()
        """) == "false,,x,false,false,0,true")
    }

    @Test func customEventsCarryTheirDetail() {
        #expect(result("""
            var x = new CustomEvent('x', { detail: { n: 7 }, bubbles: true });
            [x.detail.n, x.bubbles, x instanceof Event, new CustomEvent('x').detail === null].join()
        """) == "7,true,true,true")
    }

    @Test(arguments: [
        ("new Event()", "TypeError"), ("Event('x')", "TypeError"), ("p.dispatchEvent({ type: 'x' })", "TypeError"),
        ("p.addEventListener('x')", "TypeError"), ("p.addEventListener('x', 5)", "TypeError"),
        ("var x = new Event('x'); p.addEventListener('x', function () { log.push(nameOf(function () { p.dispatchEvent(x); })); }); p.dispatchEvent(x); throw { name: log.join() }", "InvalidStateError"),
    ])
    func misuseIsRefused(code: String, expected: String) {
        #expect(result("nameOf(function () { \(code) })") == expected)
    }

    // MARK: - Handlers

    @Test func aHandlerPropertyRunsInTheOrderItWasSetAndCanBeRemoved() {
        #expect(result("""
            p.onclick = note('first'); p.addEventListener('click', note('b')); p.onclick = note('a');
            p.dispatchEvent(new Event('click'));
            p.onclick = null;
            p.dispatchEvent(new Event('click'));
            log.join() + '|' + p.onclick
        """) == "a2,b2,b2|null")
    }

    @Test func aHandlerThatReturnsFalsePreventsTheDefault() {
        #expect(result("p.onclick = function () { return false; }; String(p.dispatchEvent(new Event('click', { cancelable: true })))") == "false")
    }

    // MARK: - Events from the browser

    @Test func aClickIsTrustedAndItsTargetIsTheElementNotTheText() throws {
        let page: LayoutTestPage = Self.page()
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "test", code: Self.setUp + """
            document.addEventListener('click', function (event) {
              log.push(event.target.id, event.isTrusted, event.bubbles, event.cancelable); event.preventDefault();
            });
        """)
        let text: DOMRef = try #require(page.firstElement(id: "p")?.children.first)
        #expect(js.dispatchEvent(type: "click", el: text))
        #expect(js.evaluate("log.join()") == "p,true,true,true")
    }

    @Test func aListenerThatCrashesDoesNotPreventTheDefault() throws {
        let page: LayoutTestPage = Self.page()
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "test", code: Self.setUp + "p.addEventListener('click', function () { throw new Error('expected by EventTargetTests'); })")
        #expect(js.dispatchEvent(type: "click", el: try #require(page.firstElement(id: "p")).ref) == false)
    }

    @Test(arguments: ["focus", "blur"])
    func focusEventsDoNotBubble(type: String) throws {
        let page: LayoutTestPage = Self.page()
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "test", code: Self.setUp + "p.addEventListener('\(type)', note('p')); box.addEventListener('\(type)', note('box'))")
        _ = js.dispatchEvent(type: type, el: try #require(page.firstElement(id: "p")).ref)
        #expect(js.evaluate("log.join()") == "p2")
    }

    private func result(_ code: String) -> String? {
        let page: LayoutTestPage = Self.page()
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "setUp", code: Self.setUp)
        return js.evaluate(code)
    }

    private static func page() -> LayoutTestPage {
        return LayoutTestPage(html: #"<div id="box"><p id="p">text</p></div>"#, rules: "")
    }
}
