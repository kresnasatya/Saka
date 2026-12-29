import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PrivateScopeTests {
    private static let privateNames: String = """
        Object.getOwnPropertyNames(globalThis).filter(function (name) { return name[0] === '_'; }).join()
        """

    // MARK: - What a page sees

    @Test func aPageSeesNoPrivateNames() async throws {
        try await IframePage.open(.sameOrigin) { page in
            #expect(page.outer.evaluate(Self.privateNames) == "")
            #expect(page.inner.evaluate(Self.privateNames) == "")
            #expect(page.outer.evaluate("""
                var inside = document.getElementById('f').contentWindow;
                Object.getOwnPropertyNames(inside).concat(Reflect.ownKeys(inside).map(String)).filter(function (name) { return name[0] === '_'; }).join()
            """) == "")
        }
    }

    @Test(arguments: [
        "_requestSend", "_setCookie", "_storageGet", "_shadowRoot", "_stylesheetSource", "_windowScope", "_navigationRecord", "__nodes", "__cryptoKeys", "__exposeClass", "__scope", "__location",
    ])
    func aPrivateNameCannotBeUsed(name: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        #expect(js.evaluate("typeof \(name) + typeof window['\(name)'] + (0, eval)('typeof \(name)') + new Function('return typeof \(name)')()") == "undefinedundefinedundefinedundefined")
    }

    @Test func aWorkerSeesNoPrivateNames() async throws {
        try await ScriptedSite(files: ["/": "<html><body></body></html>", "/w.js": "postMessage('found ' + \(Self.privateNames))"]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var got; new Worker('/w.js').onmessage = function (event) { got = event.data; };")
            #expect(await ScriptedSite.wait({ js.evaluate("typeof got") == "string" }))
            #expect(js.evaluate("got") == "found ")
        }
    }

    // MARK: - What a page cannot break

    @Test func namesOfThePageDoNotChangeTheBrowser() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=p title=old>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "test", code: """
            var __nodes = null, _getAttribute = null, __scope = null, _setAttribute = function () { throw new Error('used'); };
            function __dispatch() { throw new Error('used'); }
            var p = document.getElementById('p'), seen = [];
            p.addEventListener('x', function () { seen.push('heard'); });
            p.dispatchEvent(new Event('x')); p.setAttribute('title', 'new'); seen.push(p.getAttribute('title'));
        """)
        #expect(js.evaluate("seen.join()") == "heard,new")
    }

    // MARK: - What stays public

    // Web IDL §3.7.6: an operation of the window can be listed, replaced and deleted.
    @Test(arguments: ["fetch", "setTimeout", "clearTimeout", "getComputedStyle", "matchMedia", "queueMicrotask", "structuredClone", "requestAnimationFrame", "cancelAnimationFrame", "postMessage", "close", "blur", "focus", "atob", "btoa"])
    func functionsOfTheWindowArePublic(name: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        #expect(JSRuntime(frame: page.frame).evaluate("""
            var property = Object.getOwnPropertyDescriptor(window, '\(name)');
            [typeof property.value, property.value.name, property.enumerable, property.writable, property.configurable].join()
        """) == "function,\(name),true,true,true")
    }

    // Web IDL §3.7.1: an interface object is not listed.
    @Test(arguments: ["Node", "Window", "Storage", "XMLHttpRequest", "Performance", "Crypto", "DOMStringMap", "NodeFilter", "CSS"])
    func classesOfTheWindowAreNotListed(name: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        #expect(JSRuntime(frame: page.frame).evaluate("[typeof \(name) !== 'undefined', Object.keys(window).indexOf('\(name)')].join()") == "true,-1")
    }
}
