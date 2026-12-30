import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct CreateEventTests {
    private static let caught: String = "function caught(work) { try { work(); return 'none'; } catch (error) { return error.name; } }"

    // MARK: - document.createEvent

    // DOM §4.5 "createEvent"
    @Test(arguments: [
        ("Event", "Event"), ("events", "Event"), ("HTMLEvents", "Event"), ("svgevents", "Event"), ("CustomEvent", "CustomEvent"), ("UIEvent", "UIEvent"), ("UIEvents", "UIEvent"),
        ("MouseEvent", "MouseEvent"), ("mouseevents", "MouseEvent"), ("MessageEvent", "MessageEvent"), ("StorageEvent", "StorageEvent"), ("HashChangeEvent", "HashChangeEvent"), ("KeyboardEvent", "KeyboardEvent"),
    ])
    func anOldNameGivesTheClass(name: String, expected: String) {
        #expect(evaluate("var e = document.createEvent('\(name)'); [Object.getPrototypeOf(e) === \(expected).prototype, e.type, e.bubbles, e.cancelable, e.isTrusted, e.timeStamp > 0].join()") == "true,,false,false,false,true")
    }

    // DOM §4.5 "createEvent": a class that is not there is refused.
    @Test(arguments: ["", "Mine", "TouchEvent", "PointerEvent", "ErrorEvent", "Event ", "toString", "__proto__"])
    func anotherNameIsRefused(name: String) {
        #expect(evaluate("caught(function () { document.createEvent('\(name)'); })") == "NotSupportedError")
    }

    @Test func aNameIsNeeded() {
        #expect(evaluate("[caught(function () { document.createEvent(); }), caught(function () { Document.prototype.createEvent.call({}, 'Event'); })].join()") == "TypeError,TypeError")
    }

    @Test func aDocumentMadeByAScriptCanMakeEventsToo() {
        #expect(evaluate("document.implementation.createHTMLDocument('').createEvent('Event') instanceof Event ? 'yes' : 'no'") == "yes")
    }

    // MARK: - initEvent

    // DOM §2.7 "dispatchEvent"
    @Test func anEventCannotBeSentBeforeItIsInitialized() {
        #expect(evaluate("""
            var log = [], e = document.createEvent('Event'); document.body.addEventListener('x', function (event) { log.push(event.type, event.bubbles, event.cancelable, event.isTrusted); });
            log.push(caught(function () { document.body.dispatchEvent(e); })); e.initEvent('x', true, true); log.push(document.body.dispatchEvent(e)); log.join()
        """) == "InvalidStateError,x,true,true,false,true")
    }

    // DOM §2.2 "initialize"
    @Test func initializingAgainClearsWhatHappened() {
        #expect(evaluate("""
            var e = new Event('x', { bubbles: true, cancelable: true }); document.body.addEventListener('x', function (event) { event.preventDefault(); event.stopPropagation(); }); document.body.dispatchEvent(e);
            var before = [e.defaultPrevented, e.target === document.body].join(); e.initEvent('y'); [before, e.type, e.bubbles, e.cancelable, e.defaultPrevented, e.target].join()
        """) == "true,true,y,false,false,false,")
    }

    @Test func initializingAStoppedEventLetsItRunAgain() {
        #expect(evaluate("var ran = 0, e = new Event('x'); e.stopPropagation(); e.initEvent('x'); document.body.addEventListener('x', function () { ran += 1; }); document.body.dispatchEvent(e); String(ran)") == "1")
    }

    @Test func anEventOnItsWayIsNotChanged() {
        #expect(evaluate("var types = []; document.body.addEventListener('x', function (event) { event.initEvent('y', true, true); types.push(event.type, event.bubbles); }); document.body.dispatchEvent(new Event('x')); types.join()") == "x,false")
    }

    @Test(arguments: ["new Event('x').initEvent()", "new CustomEvent('x').initCustomEvent()", "new UIEvent('x').initUIEvent()", "new MouseEvent('x').initMouseEvent()", "Event.prototype.initEvent.call({}, 'x')"])
    func aTypeAndAnEventAreNeeded(code: String) {
        #expect(evaluate("caught(function () { \(code); })") == "TypeError")
    }

    // MARK: - The other classes

    // DOM §2.4
    @Test func aCustomEventCarriesData() {
        #expect(evaluate("var e = document.createEvent('CustomEvent'), before = e.detail; e.initCustomEvent('x', true, false, 5); var after = [e.type, e.bubbles, e.cancelable, e.detail].join(); e.initCustomEvent('y'); [before === null, after, e.detail === null].join()")
            == "true,x,true,false,5,true")
    }

    // UI Events §6.1.1 and Pointer Events 4 §16.1
    @Test func aMouseEventTakesItsPlaceAndKeys() {
        #expect(evaluate("""
            var e = document.createEvent('MouseEvents'); e.initMouseEvent('click', true, true, window, 2, 10, 20, 30, 40, true, false, true, false, 1, document.body);
            [e.type, e.bubbles, e.cancelable, e.view === window, e.detail, e.screenX, e.screenY, e.clientX, e.clientY, e.ctrlKey, e.altKey, e.shiftKey, e.metaKey, e.button, e.relatedTarget === document.body].join()
        """) == "click,true,true,true,2,10,20,30,40,true,false,true,false,1,true")
        #expect(evaluate("var e = document.createEvent('UIEvent'); e.initUIEvent('x', false, true, null, 3); [e.type, e.bubbles, e.cancelable, e.view, e.detail].join()") == "x,false,true,,3")
    }

    @Test func aPageThatReplacesAClassStillGetsTheRightOne() {
        #expect(evaluate("var Own = MouseEvent; window.MouseEvent = undefined; document.createEvent('MouseEvent') instanceof Own ? 'yes' : 'no'") == "yes")
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.run(script: "caught", code: Self.caught)
            return js.evaluate(code)
        })
    }
}
