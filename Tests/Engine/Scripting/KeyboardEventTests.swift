import Testing

@testable import Engine
@testable import TestSupport

// UI Events §3.5.1
@Suite(.serialized)
@MainActor
struct KeyboardEventTests {
    @Test(arguments: [
        ("var e = new KeyboardEvent('keydown'); [e.type, e.key, e.code, e.location, e.repeat, e.isComposing, e.ctrlKey, e.shiftKey, e.altKey, e.metaKey, e.bubbles, e.cancelable, e.composed, e.isTrusted, e.detail, e.view]", "keydown,,,0,false,false,false,false,false,false,false,false,false,false,0,"),
        ("var e = new KeyboardEvent('x', { key: 'A', code: 'KeyA', location: 2, repeat: true, isComposing: true, ctrlKey: 1, shiftKey: true, altKey: true, metaKey: true, bubbles: true, view: window }); [e.key, e.code, e.location, e.repeat, e.isComposing, e.ctrlKey, e.shiftKey, e.altKey, e.metaKey, e.bubbles, e.view === window]",
            "A,KeyA,2,true,true,true,true,true,true,true,true"),
        ("var e = new KeyboardEvent('x', { key: undefined, code: null, location: -1, repeat: 0 }); [e.key === '', e.code, e.location, e.repeat]", "true,null,4294967295,false"),
        ("[KeyboardEvent.prototype instanceof UIEvent, KeyboardEvent.length, KeyboardEvent.name, String(new KeyboardEvent('x')), typeof new KeyboardEvent('x').getModifierState]", "true,1,KeyboardEvent,[object KeyboardEvent],function"),
        ("['STANDARD', 'LEFT', 'RIGHT', 'NUMPAD'].map(function (n) { return KeyboardEvent['DOM_KEY_LOCATION_' + n] + KeyboardEvent.prototype['DOM_KEY_LOCATION_' + n]; })", "0,2,4,6"),
        ("[nameOf(function () { new KeyboardEvent(); }), nameOf(function () { KeyboardEvent('x'); }), nameOf(function () { KeyboardEvent.prototype.key; }), nameOf(function () { new KeyboardEvent('x', { view: 3 }); }), nameOf(function () { new KeyboardEvent('x', { key: Symbol() }); })]", "TypeError,TypeError,TypeError,TypeError,TypeError"),
        ("var e = new KeyboardEvent('x', { key: 'a' }); e.key = 'b'; Object.defineProperty(e, 'keyCode', { value: 7 }); [e.key, e.keyCode]", "a,7"),
    ])
    func aScriptCanMakeOne(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    // UI Events §7.1 and §7.2
    @Test(arguments: [
        ("var e = new KeyboardEvent('x'); [e.keyCode, e.charCode, e.which]", "0,0,0"), ("var e = new KeyboardEvent('x', { keyCode: 65 }); [e.keyCode, e.charCode, e.which]", "65,0,65"),
        ("var e = new KeyboardEvent('x', { keyCode: 65, charCode: 97 }); [e.keyCode, e.charCode, e.which]", "65,97,97"), ("new KeyboardEvent('x', { keyCode: 65, which: 9 }).which", "9"), ("new UIEvent('x', { which: 4 }).which", "4"),
        ("[new UIEvent('x').which, new MouseEvent('x').which, new MouseEvent('x', { button: 2 }).which, new PointerEvent('x', { button: -1 }).which]", "0,1,3,0"), ("'which' in new Event('x')", "false"),
    ])
    func theOldNumbersAreThere(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    // UI Events §3.5.3
    @Test(arguments: ["KeyboardEvent", "MouseEvent"])
    func modifiersCanBeAsked(constructor: String) {
        #expect(evaluate("""
            var e = new \(constructor)('x', { ctrlKey: true, modifierCapsLock: true, modifierAltGraph: 0 });
            [['Control', 'CapsLock', 'AltGraph', 'Shift', 'Alt', 'Meta', 'control', 'toString', ''].map(function (n) { return e.getModifierState(n); }), nameOf(function () { e.getModifierState(); })]
        """) == "true,true,false,false,false,false,false,false,false,TypeError")
    }

    // UI Events §6.1.2
    @Test func anOldEventIsInitialized() {
        #expect(evaluate("""
            var e = document.createEvent('KeyboardEvent'); e.initKeyboardEvent('keyup', true, true, window, 'Enter', 3, true, false, true, false); var first = [e.type, e.bubbles, e.cancelable, e.view === window, e.key, e.location, e.ctrlKey, e.altKey, e.shiftKey, e.metaKey, e.isTrusted];
            e.initKeyboardEvent('x'); [first, e.type, e.bubbles, e.view, e.key === '', e.location, e.ctrlKey, nameOf(function () { e.initKeyboardEvent(); })]
        """) == "keyup,true,true,true,Enter,3,true,false,true,false,false,x,false,,true,0,false,TypeError")
    }

    @Test func anOldEventOnItsWayStaysAsItIs() {
        #expect(evaluate("var seen; document.body.addEventListener('x', function (e) { e.initKeyboardEvent('y', true, true, window, 'z'); seen = [e.type, e.key]; }); document.body.dispatchEvent(new KeyboardEvent('x', { key: 'a' })); seen") == "x,a")
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.run(script: "helper", code: IframePage.errorName)
            js.run(script: "test", code: "var code = \(Self.quoted(code)); var result = String((0, eval)(code));")
            return js.evaluate("result")
        })
    }

    private static func quoted(_ code: String) -> String {
        return "\"" + code.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n") + "\""
    }
}
