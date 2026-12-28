import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NativeSourceTests {
    // The names of all functions a script can reach from the global object that show their JavaScript.
    private static let shown: String = """
        (function () {
          var seen = new Set(), found = [];
          function look(object, path) {
            if (Object(object) !== object || seen.has(object)) return;
            seen.add(object);
            if (typeof object === 'function' && !/\\{\\s*\\[native code\\]\\s*\\}$/.test(Function.prototype.toString.call(object))) found.push(path);
            Reflect.ownKeys(object).forEach(function (key) {
              var property = Object.getOwnPropertyDescriptor(object, key), name = path + '.' + String(key);
              if (!property || /^(nameOf|w|f)$/.test(String(key))) return;
              look(property.value, name); look(property.get, name); look(property.set, name);
            });
            look(Object.getPrototypeOf(object), path + '.__proto__');
          }
          look(globalThis, 'global'); if (globalThis.document) { look(document, 'document'); look(document.body, 'body'); }
          return found.slice(0, 20).join() + ' of ' + (seen.size > 1000);
        })()
        """

    // MARK: - The browser's functions

    // ECMAScript §20.2.3.5
    @Test func noFunctionOfTheBrowserShowsItsSource() async throws {
        try await IframePage.open(.sameOrigin) { page in
            #expect(page.outer.evaluate(Self.shown) == " of true")
            #expect(page.outer.evaluate("var w = document.getElementById('f').contentWindow; [w.fetch, w.postMessage, w.close, w.Node, parent.focus].filter(function (f) { return !/native code/.test(f); }).length") == 0)
        }
    }

    @Test func noFunctionOfAWorkerShowsItsSource() async throws {
        try await ScriptedSite(files: ["/": "<html><body></body></html>", "/w.js": "postMessage(\(Self.shown))"]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var got; new Worker('/w.js').onmessage = function (event) { got = event.data; };")
            #expect(await ScriptedSite.wait({ js.evaluate("typeof got") == "string" }))
            #expect(js.evaluate("got") == " of true")
        }
    }

    @Test(arguments: [
        ("postMessage", "postMessage"), ("fetch", "fetch"), ("Node", "Node"), ("EventTarget", "EventTarget"), ("Element.prototype.append", "append"), ("Node.prototype.appendChild", "appendChild"), ("XMLHttpRequest.prototype.send", "send"), ("Function.prototype.toString", "toString"),
        ("Headers.prototype[Symbol.iterator]", "entries"),
    ])
    func aFunctionShowsItsName(code: String, name: String) {
        #expect(Self.evaluate("\(code).toString()") == "function \(name)() {\n    [native code]\n}")
    }

    // MARK: - Other functions

    @Test(arguments: [
        ("(function () {}).toString()", "function () {}"), ("String(function mine(a) { return a; })", "function mine(a) { return a; }"), ("(class Mine { go() {} }).toString()", "class Mine { go() {} }"),
        ("(a => a).toString()", "a => a"), ("'' + new Function('a', 'return a')", "function anonymous(a\n) {\nreturn a\n}"),
        ("Array.prototype.map.toString()", "function map() {\n    [native code]\n}"),
        ("var name = 'none'; try { Function.prototype.toString.call({}); } catch (error) { name = error.name; } name", "TypeError"),
    ])
    func functionsOfThePageAndTheLanguageStayTheSame(code: String, expected: String) {
        #expect(Self.evaluate(code) == expected)
    }

    @Test func toStringLooksLikeTheOriginal() {
        #expect(Self.evaluate("""
            var p = Object.getOwnPropertyDescriptor(Function.prototype, 'toString');
            [p.enumerable, p.writable, p.configurable, p.value.length, p.value.name, 'prototype' in p.value].join()
        """) == "false,true,true,0,toString,false")
    }

    @Test func aPageCannotReadTheSourceOnItsWay() {
        #expect(Self.evaluate("""
            var seen = [];
            ['indexOf', 'includes', 'match', 'replace', 'search'].forEach(function (name) { var old = String.prototype[name]; String.prototype[name] = function () { seen.push(String(this).length); return old.apply(this, arguments); }; });
            ['test', 'exec'].forEach(function (name) { var old = RegExp.prototype[name]; RegExp.prototype[name] = function (text) { seen.push(name); return old.call(this, text); }; });
            var text = fetch.toString(); seen.length + text.slice(0, 14)
        """) == "0function fetch")
    }

    // MARK: - Helpers

    private static func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, { JSRuntime(frame: page.frame).evaluate(code) })
    }
}
