import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct IframeDocumentTests {
    private static let insert: String = """
        var log = [], f = document.createElement('iframe');
        f.addEventListener('load', function (event) { log.push('load', event.isTrusted, event.target === f); });

        """

    // MARK: - Blank documents

    @Test(arguments: ["", "f.src = '';", "f.src = 'about:blank';", "f.src = 'about:blank#x';", "f.src = 'nonsense:x';"])
    func aBlankIframeIsReadyAsSoonAsItIsInserted(setSource: String) async throws {
        try await open { tab in
            #expect(tab.rootFrame.js.evaluate(Self.insert + setSource + """
                log.push('before'); document.body.appendChild(f); log.push('after');
                var d = f.contentDocument;
                log.push(d.readyState, d.body.innerHTML === '', d.head !== null, f.contentWindow.location.href.slice(0, 11));
                log.join()
            """) == "before,load,true,true,after,complete,true,true,about:blank")
            #expect(tab.allFrames.count == 2)
            #expect(tab.allFrames.allSatisfy({ $0.loaded }))
        }
    }

    @Test func aBlankDocumentBelongsToThePageThatMadeIt() async throws {
        try await open(files: ["/dir/x.js": "window.name2 = 'ran in ' + location.href", "/dir/data.txt": "body"], path: "/dir/page") { tab in
            tab.rootFrame.js.run(script: "test", code: "localStorage.k = 'v'; document.cookie = 'c=1';" + Self.insert + """
                document.body.appendChild(f);
                var w = f.contentWindow, d = f.contentDocument, s = d.createElement('script'), a = d.createElement('a');
                a.href = 'other';
                s.src = 'x.js';
                d.head.appendChild(s);
                var x = new w.XMLHttpRequest();
                x.open('GET', 'data.txt', false);
                x.send();
            """)
            let origin: String = "https://" + tab.url.host
            #expect(tab.rootFrame.js.evaluate("[w.origin, w.localStorage.k, d.cookie, a.href, w.name2, x.responseText].join('|')")
                == "\(origin)|v|c=1|\(origin)/dir/other|ran in about:blank|body")
        }
    }

    @Test func aBlankDocumentKeepsThePolicyOfThePage() async throws {
        let page: String = """
            <html><head><meta http-equiv="Content-Security-Policy" content="script-src 'nonce-good'"></head><body></body></html>
            """
        try await open(page) { tab in
            #expect(tab.rootFrame.js.evaluate(Self.insert + """
                document.body.appendChild(f);
                var name = 'none';
                try { f.contentWindow.eval('1'); } catch (error) { name = error.name; }
                var s = f.contentDocument.createElement('script');
                s.src = '/x.js';
                f.contentDocument.body.appendChild(s);
                [name, typeof f.contentWindow.ran].join()
            """) == "EvalError,undefined")
        }
    }

    @Test func aPageThatRefusesToBeFramedLeavesNothingToRead() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .answer(
            status: 200, headers: ["Content-Type": "text/html", "X-Frame-Options": "DENY"], body: "<p>secret</p>"
        ))
        defer { server.stop() }
        let address: String = try await server.start()
        try await open(#"<html><body><iframe src="\#(address)"></iframe></body></html>"#) { tab in
            try #require(await ScriptedSite.wait({ !tab.isLoading }))
            let child: Frame = try #require(tab.allFrames.first(where: { $0 !== tab.rootFrame }))
            #expect(child.js.evaluate("[origin, document.body.textContent.indexOf('secret')].join()") == "null,-1")
        }
    }

    @Test func textPutInABlankDocumentIsShown() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: Self.insert + "document.body.appendChild(f); f.contentDocument.body.innerHTML = '<p>written inside</p>'")
            tab.browser?.advanceFrame()
            #expect(tab.rootFrame.displayList.contains(where: { "\($0)".contains("written") }))
        }
    }

    @Test func aClickInABlankDocumentReachesItsScripts() async throws {
        try await open { tab in
            tab.rootFrame.js.run(script: "test", code: Self.insert + """
                document.body.appendChild(f);
                var clicks = 0;
                f.contentDocument.addEventListener('click', function () { clicks++; });
                f.contentDocument.body.innerHTML = '<p>text</p>';
            """)
            tab.browser?.advanceFrame()
            let x: Double = try #require(tab.rootFrame.js.evaluate("f.getBoundingClientRect().left + 20"))
            let y: Double = try #require(tab.rootFrame.js.evaluate("f.getBoundingClientRect().top + 43"))
            tab.click(x: x, y: y)
            #expect(tab.rootFrame.js.evaluate("clicks") == 1)
        }
    }

    // MARK: - The load event

    @Test func anIframeOfThePageSendsLoadAfterItsOwnWindow() async throws {
        let page: String = """
            <html><body><iframe id="f" src="/inner"></iframe><script>
            var log = [], f = document.getElementById('f');
            f.onload = function () { log.push('element', f.contentDocument.readyState, f.contentDocument.getElementById('p').textContent); };
            </script></body></html>
            """
        let inner: String = #"<html><body><p id="p">x</p><script>onload = function () { parent.log.push('window'); }</script></body></html>"#
        try await open(page, files: ["/inner": inner]) { tab in
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("log.length >= 4") == true }))
            #expect(tab.rootFrame.js.evaluate("log.join()") == "window,element,complete,x")
        }
    }

    @Test func aParsedBlankIframeTellsItsListeners() async throws {
        let page: String = #"<html><body><iframe id="f" onload="window.count = (window.count || 0) + 1"></iframe></body></html>"#
        try await open(page) { tab in
            #expect(tab.rootFrame.js.evaluate("count") == 1)
        }
    }

    @Test(arguments: ["http://127.0.0.1:1/gone", "/inner"])
    func loadIsSentOnceEvenWhenThePageCannotBeFetched(source: String) async throws {
        try await open(files: ["/inner": IframePage.inner]) { tab in
            tab.rootFrame.js.run(script: "test", code: Self.insert + "f.src = '\(source)'; document.body.appendChild(f); log.push('after')")
            #expect(await ScriptedSite.wait({ !tab.isLoading && tab.rootFrame.js.evaluate("log.length > 1") == true }))
            #expect(tab.rootFrame.js.evaluate("log.join()") == "after,load,true,true")
        }
    }

    @Test func aLoadListenerMayRemoveOrAddIframes() async throws {
        try await open { tab in
            #expect(tab.rootFrame.js.evaluate(Self.insert + """
                var second = document.createElement('iframe');
                f.onload = function () { f.remove(); document.body.appendChild(second); };
                document.body.appendChild(f);
                [f.contentWindow, second.contentWindow === window[0], length].join()
            """) == ",true,1")
            #expect(tab.allFrames.count == 2)
        }
    }

    // MARK: - When it loads again

    @Test func otherAttributesDoNotLoadThePageAgain() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.outer.run(script: "test", code: """
                w.mark = 'kept';
                ['width', 'height', 'title', 'style', 'allow', 'loading'].forEach(function (name) { f.setAttribute(name, '100'); });
                f.removeAttribute('title');
                document.body.appendChild(document.createElement('p'));
            """)
            #expect(!page.tab.isLoading)
            #expect(page.outer.evaluate("w.mark") == "kept")
        }
    }

    @Test(arguments: [("f.src = '/second'", "/second"), ("f.src = '/inner'", "/inner"), ("f.src = 'about:blank'", "blank"), ("f.removeAttribute('src')", "blank")])
    func aNewSourceLoadsInTheSameWindow(code: String, path: String) async throws {
        try await IframePage.open(.sameOrigin, files: ["/second": IframePage.inner]) { page in
            let old: JSRuntime = page.inner
            page.outer.run(script: "test", code: "var loads = 0; f.onload = function () { loads++; }; w.mark = 'old'; \(code)")
            #expect(await ScriptedSite.wait({ page.outer.evaluate("loads") == 1 && !page.tab.isLoading }))
            #expect(page.inner !== old)
            #expect(page.child.url.path == path)
            #expect(page.outer.evaluate("[w === f.contentWindow, w === window[0], length, w.mark, f.contentDocument.readyState].join()") == "true,true,1,,complete")
        }
    }

    @Test func aPageInsideItselfIsNotLoadedAgain() async throws {
        try await open(#"<html><body><iframe src="/"></iframe><iframe src="/#top"></iframe></body></html>"#) { tab in
            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(tab.allFrames.count == 3)
            #expect(tab.rootFrame.js.evaluate("[window[0].location.href, window[1].location.href].join()") == "about:blank,about:blank")
        }
    }

    @Test func aRemovedIframeStopsLoading() async throws {
        try await open(#"<html><body><iframe id="f" src="/slow"></iframe></body></html>"#, files: ["/slow": #"<iframe src="/slow2"></iframe>"#]) { tab in
            tab.rootFrame.js.run(script: "test", code: "var loads = 0, f = document.getElementById('f'); f.onload = function () { loads++; }; f.remove()")
            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            #expect(tab.allFrames.count == 1)
            #expect(tab.rootFrame.js.evaluate("loads") == 0)
        }
    }

    // MARK: - Helpers

    private func open(
        _ page: String = "<html><body></body></html>", files: [String: String] = [:], path: String = "/", _ check: (BrowserTab) async throws -> Void
    ) async throws {
        let all: [String: String] = [path: page, "/x.js": "window.ran = true"].merging(files, uniquingKeysWith: { _, new in new })
        try await ScriptedSite(path: path, files: all).open(check)
    }
}
