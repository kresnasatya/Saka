import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct WindowAccessTests {
    // MARK: - Relatives

    @Test func theTopWindowIsItsOwnParent() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        #expect(js.evaluate("""
            [parent === window, top === window, frames === window, length, opener, closed, frameElement].join()
        """) == "true,true,true,0,,false,")
    }

    @Test(arguments: IframePage.Child.allCases)
    func everyWayToReachAWindowGivesTheSameObject(child: IframePage.Child) async throws {
        try await IframePage.open(child, attributes: #"name="box2""#) { page in
            #expect(page.outer.evaluate("""
                [length, w === f.contentWindow, w === window[0], w === frames[0], w === frames.box2, w.window === w, w.self === w,
                 w.frames === w, w.parent === window, w.top === window, w.length, w.closed, w.opener].join()
            """) == "1,true,true,true,true,true,true,true,true,true,0,false,")
            #expect(page.inner.evaluate("[parent !== window, parent === top, parent.parent === parent, parent[0] === window, parent.length].join()")
                == "true,true,true,true,1")
        }
    }

    @Test func onlyAnIframeHasAWindow() async throws {
        try await IframePage.open(.sameOrigin) { page in
            #expect(page.outer.evaluate("""
                var loose = document.createElement('iframe');
                [document.body.contentWindow, document.body.contentDocument, loose.contentWindow === null, loose.contentDocument === null].join()
            """) == ",,true,true")
        }
    }

    // MARK: - The same origin

    @Test func framesOfOneOriginShareObjects() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.outer.run(script: "test", code: "w.shared = { n: 7 }; window.fromOuter = 'outer'")
            #expect(page.inner.evaluate("""
                shared.seen = true;
                [shared.n, parent.fromOuter, frameElement === parent.document.getElementById('f'), frameElement.id].join()
            """) == "7,outer,true,f")
            #expect(page.outer.evaluate("""
                [w.shared.seen, f.contentDocument.getElementById('inner').textContent, w.document === f.contentDocument, w.Array !== Array,
                 w.eval('typeof shared'), 'shared' in w, delete w.shared, 'shared' in w].join()
            """) == "true,inner text,true,true,object,true,true,false")
        }
    }

    @Test func aScriptCanBuildTheDocumentOfItsFrame() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.outer.run(script: "test", code: """
                var d = f.contentDocument, p = d.createElement('p');
                p.id = 'added';
                d.body.appendChild(p);
            """)
            #expect(page.inner.evaluate("document.getElementById('added') !== null") == true)
            #expect(page.outer.evaluate("document.getElementById('added') === null") == true)
        }
    }

    @Test(arguments: [
        ("body.appendChild(own)", "NotSupportedError"), ("body.insertBefore(own, body.firstChild)", "NotSupportedError"), ("body.replaceChildren(own)", "NotSupportedError"),
        ("body.insertBefore(body.firstChild, own)", "NotFoundError"), ("body.removeChild(own)", "NotFoundError"),
    ])
    func theBoxOfAFrameIsRefusedInsideItInsteadOfMixedUp(code: String, expected: String) async throws {
        try await IframePage.open(.sameOrigin) { page in
            #expect(page.outer.evaluate("""
                var body = f.contentDocument.body, before = body.innerHTML, own = document.getElementById('box');
                nameOf(function () { \(code); }) + (body.innerHTML === before) + (own.parentNode === document.body)
            """) == expected + "truetrue")
        }
    }

    @Test func eventsCrossBetweenFramesOfOneOrigin() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.outer.run(script: "test", code: """
                var log = [];
                document.addEventListener('up', function (event) { log.push(event.type, event.isTrusted, event.detail); });
                w.addEventListener('down', function (event) { log.push(event.type); });
                w.onmessage = function () {};
                w.dispatchEvent(new Event('down'));
            """)
            page.inner.run(script: "test", code: """
                parent.document.dispatchEvent(new CustomEvent('up', { detail: 7 }));
                dispatchEvent(new Event('down'));
            """)
            #expect(page.outer.evaluate("log.join() + typeof w.onmessage + typeof onmessage") == "down,up,false,7,downfunctionobject")
        }
    }

    @Test func aDocumentKnowsItsWindowUntilItsFrameIsGone() async throws {
        try await IframePage.open(.sameOrigin) { page in
            #expect(page.inner.evaluate("document.defaultView === window") == true)
            #expect(page.outer.evaluate("""
                w.shared = 7;
                var d = f.contentDocument, before = [document.defaultView === window, d.defaultView.shared, d.defaultView.Array === w.Array];
                f.remove();
                before.concat(d.defaultView === null).join()
            """) == "true,7,true,true")
        }
    }

    // MARK: - Another origin

    @Test(arguments: [
        "w.document", "w.secret", "w.secret = 1", "w.eval", "w.Array", "w.addEventListener", "w[5]", "w.fetch", "w.name",
        "'document' in w", "delete w.secret", "Object.getOwnPropertyDescriptor(w, 'document')", "Object.defineProperty(w, 'x', { value: 1 })",
        "w.location.href", "w.location.reload", "w.location.hash = 'x'", "String(w)",
    ])
    func anotherOriginIsClosed(code: String) async throws {
        try await IframePage.open(.otherOrigin) { page in
            page.inner.run(script: "test", code: "var secret = 'secret'")
            #expect(page.outer.evaluate("nameOf(function () { \(code); })") == "SecurityError")
            #expect(page.inner.evaluate("var w = parent; nameOf(function () { \(code); })") == "SecurityError")
            #expect(page.inner.evaluate("secret") == "secret")
        }
    }

    @Test func whatAnotherOriginShowsBelongsToTheReader() async throws {
        try await IframePage.open(.otherOrigin) { page in
            #expect(page.outer.evaluate("""
                [f.contentDocument, w.then, Object.getPrototypeOf(w), w.postMessage instanceof Function, w.close instanceof Function,
                 Reflect.setPrototypeOf(w, {}), Reflect.preventExtensions(w), 'postMessage' in w].join()
            """) == ",,,true,true,false,false,true")
            #expect(page.outer.evaluate("Object.getOwnPropertyNames(w).sort().join()")
                == "blur,close,closed,focus,frames,length,location,opener,parent,postMessage,self,then,top,window")
            #expect(page.inner.evaluate("frameElement === null") == true)
        }
    }

    @Test func theFunctionsUnderTheWindowsCheckTheOriginThemselves() async throws {
        try await IframePage.open(.otherOrigin) { page in
            let outer: Int = page.tab.rootFrame.windowID
            WindowBridge(frame: { page.child }, element: { _ in nil }).register(on: page.inner.engine)
            WindowBridge(frame: { page.tab.rootFrame }, element: { _ in nil }).register(on: page.outer.engine)
            #expect(page.inner.evaluate("typeof _windowScope(\(outer)) + typeof _windowScope(-1) + typeof _windowScope(99)")
                == "undefinedundefinedundefined")
            #expect(page.outer.evaluate("typeof _windowScope(\(page.child.windowID))") == "undefined")
            #expect(page.outer.evaluate("typeof _windowScope(\(outer))") == "object")
        }
    }

    // MARK: - Moving to another page

    @Test func aWindowFollowsItsFrameButItsOldDocumentDoesNot() async throws {
        let secret: String = #"<html><body><p id="secret">secret</p></body></html>"#
        try await IframePage.open(.sameOrigin, files: ["/secret": secret]) { page in
            let old: JSRuntime = page.inner
            page.outer.run(script: "test", code: """
                var d = f.contentDocument, body = d.body;
                f.src = 'https://other-site.example/secret';
            """)
            try #require(await ScriptedSite.wait({ page.inner !== old && !page.tab.isLoading }))
            #expect(page.inner.evaluate("document.getElementById('secret') !== null") == true)
            #expect(page.outer.evaluate("""
                [w === f.contentWindow, nameOf(function () { w.document; }), f.contentDocument,
                 d.getElementById('secret'), d.body, body.innerHTML, d.querySelectorAll('*').length, d.location.href].join('|')
            """) == "true|SecurityError|||||0|")
        }
    }

    @Test func aRemovedFrameIsClosedButItsObjectsStayUsable() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.inner.run(script: "test", code: "var kept = [1, 2]; var up = parent;")
            #expect(page.outer.evaluate("""
                f.remove();
                [w.closed, w.parent, w.top, w.frameElement, f.contentWindow, f.contentDocument, length, typeof window[0], w.kept.length,
                 new w.Array(3).length].join()
            """) == "true,,,,,,0,undefined,2,3")
            page.outer.run(script: "test", code: "w.postMessage('nobody', '*'); w.location = '/second'")
            #expect(page.tab.rootFrame.url.path == "/")
        }
    }

    @Test func aFrameThatRemovesItselfRunsNothingMore() async throws {
        let page: String = #"<html><body><iframe id="f" src="/leaving"></iframe></body></html>"#
        let leaving: String = """
            <html><body><script>var up = parent; up.first = true; up.document.getElementById('f').remove();</script>
            <script>up.second = true;</script></body></html>
            """
        try await ScriptedSite(files: ["/": page, "/leaving": leaving]).open { tab in
            try #require(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("window.first === true") == true && !tab.isLoading }))
            #expect(tab.rootFrame.js.evaluate("[typeof second, length].join()") == "undefined,0")
            #expect(tab.allFrames.count == 1)
        }
    }

    @Test func aRemovedFrameIsReleasedAlthoughItsWindowIsHeld() async throws {
        weak var released: Frame?
        try await IframePage.open(.sameOrigin) { page in
            released = page.child
            page.outer.run(script: "test", code: "f.remove()")
            #expect(page.outer.evaluate("typeof w.document") == "object")
        }
        #expect(await ScriptedSite.wait({ released == nil }))
    }

    @Test func pagesOfRemovedFramesAreLetGo() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var watched = []")
            for _ in 0..<60 {
                js.run(script: "test", code: """
                    (function () {
                        var f = document.createElement('iframe');
                        document.body.appendChild(f);
                        f.contentWindow.big = new Array(20000).fill(1);
                        watched.push(new WeakRef(f.contentWindow.big));
                        f.contentWindow.setInterval(function () {}, 60000);
                        f.remove();
                    })();
                """)
                try? await Task.sleep(nanoseconds: 1_000_000)
            }
            for _ in 0..<10 {
                collectGarbage(js)
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
            let left: Int = try #require(js.evaluate("watched.filter(function (ref) { return ref.deref(); }).length"))
            #expect(left < 20)
        }
    }

    // MARK: - Sandbox

    @Test(arguments: [("sandbox", "null"), (#"sandbox="allow-scripts""#, "null"), (#"sandbox="ALLOW-same-origin""#, "inner text"), ("", "inner text")])
    func aSandboxedFrameHasItsOwnOrigin(attributes: String, expected: String) async throws {
        try await IframePage.open(.sameOrigin, attributes: attributes) { page in
            #expect(page.outer.evaluate("var d = f.contentDocument; d ? d.getElementById('inner').textContent : 'null'") == expected)
            let isOwn: Bool = expected == "null"
            #expect(page.inner.evaluate("nameOf(function () { parent.document; })") == (isOwn ? "SecurityError" : "none"))
            #expect(page.inner.evaluate("nameOf(function () { localStorage; })") == (isOwn ? "SecurityError" : "none"))
            #expect(page.inner.evaluate("origin === 'null'") == isOwn)
        }
    }

    @Test func aFrameInsideASandboxIsSandboxedToo() async throws {
        let middle: String = #"<html><body><iframe src="/deep"></iframe></body></html>"#
        try await IframePage.open(.sameOrigin, attributes: "sandbox", files: ["/inner": middle, "/deep": IframePage.inner]) { page in
            let deep: Frame = try #require(page.tab.allFrames.first(where: { $0.links.parent == page.child.links.id }))
            #expect(deep.js.evaluate("var name = 'none'; try { top.document; } catch (error) { name = error.name; } name") == "SecurityError")
        }
    }

    @Test(arguments: [("sandbox", false), (#"sandbox="allow-same-origin""#, false), (#"sandbox="allow-top-navigation""#, true), ("", true)])
    func aSandboxedFrameCannotMoveTheWholePage(attributes: String, moves: Bool) async throws {
        try await IframePage.open(.otherOrigin, attributes: attributes, files: ["/second": IframePage.inner]) { page in
            let start: JSRuntime = page.outer
            page.inner.run(script: "test", code: "top.location = '/second'")
            #expect(await ScriptedSite.wait({ !page.tab.isLoading }))
            #expect((page.outer !== start) == moves)
            #expect(page.tab.url.host == (moves ? "other-site.example" : page.tab.url.host))
        }
    }

    // MARK: - Location

    @Test(arguments: ["w.location = '/second'", "w.location.href = '/second'", "w.location.replace('/second')"], IframePage.Child.allCases)
    func aFrameCanBeSentToAnotherPage(code: String, child: IframePage.Child) async throws {
        try await IframePage.open(child, files: ["/second": IframePage.inner]) { page in
            page.outer.run(script: "test", code: code)
            #expect(await ScriptedSite.wait({ page.child.url.path == "/second" && !page.tab.isLoading }))
            #expect(page.child.url.host == page.tab.url.host || child == .sameOrigin)
            #expect(page.tab.canGoBack == !code.contains("replace"))
            #expect(page.tab.url.path == "/")
        }
    }

    @Test(arguments: [("window.location = '/second'", true), ("location = '/second'", true), ("location.assign('/second')", true), ("location.replace('/second')", false)])
    func settingTheOwnLocationOpensThatPage(code: String, addsAStep: Bool) async throws {
        try await ScriptedSite(files: ["/": IframePage.inner, "/second": IframePage.inner]).open { tab in
            tab.rootFrame.js.run(script: "test", code: code)
            #expect(await ScriptedSite.wait({ tab.url.path == "/second" && tab.isLoaded && !tab.isLoading }))
            #expect(tab.canGoBack == addsAStep)
        }
    }

    @Test func anAddressThatCannotBeReadIsRefused() async throws {
        try await IframePage.open(.otherOrigin) { page in
            #expect(page.outer.evaluate("nameOf(function () { w.location = 'javascript:alert(1)'; })") == "SyntaxError")
            #expect(page.child.url.path == "/inner")
        }
    }
}
