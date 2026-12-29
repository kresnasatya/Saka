import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NavigatorTests {
    // MARK: - What it says

    @Test func itNamesTheBrowserLikeItsRequestsDo() async throws {
        let request: HTTPRequest = try await WebURL("https://navigator.test/").makeHTTPRequest(.get, referrer: nil)
        let js: JSRuntime = runtime()
        #expect(js.evaluate("navigator.userAgent") == request.headers["User-Agent"])
        #expect(js.evaluate("navigator.userAgent.indexOf('Saka/') > 0 && 'Mozilla/' + navigator.appVersion === navigator.userAgent") == true)
        #expect(js.evaluate("""
            [navigator.appCodeName, navigator.appName, navigator.product, navigator.productSub, navigator.vendor, navigator.vendorSub, navigator.platform].join('|')
        """) == "Mozilla|Netscape|Gecko|20030107|Apple Computer, Inc.||MacIntel")
    }

    @Test func itKnowsTheLanguagesAndProcessorsOfThisComputer() {
        let js: JSRuntime = runtime()
        #expect(js.evaluate("navigator.languages.join()") == PreferredLanguages.tags.joined(separator: ","))
        #expect(js.evaluate("[navigator.language === navigator.languages[0], Object.isFrozen(navigator.languages), navigator.languages === navigator.languages].join()") == "true,true,true")
        #expect(js.evaluate("navigator.hardwareConcurrency") == ProcessInfo.processInfo.activeProcessorCount)
    }

    @Test func itSaysWhatSakaCanAndCannotDo() {
        #expect(runtime().evaluate("""
            [navigator.cookieEnabled, navigator.onLine, navigator.pdfViewerEnabled, navigator.javaEnabled(), navigator.webdriver, navigator.maxTouchPoints].join()
        """) == "true,true,false,false,false,0")
    }

    @Test func withoutAPDFViewerThereAreNoPlugins() {
        #expect(runtime().evaluate("""
            var p = navigator.plugins, m = navigator.mimeTypes;
            [p.length, p.item(0), p.namedItem('PDF Viewer'), p[0], p.refresh(), Array.from(p).length, m.length, m.item(0), m.namedItem('text/pdf'), Array.from(m).length,
              p === navigator.plugins, m === navigator.mimeTypes, p instanceof PluginArray, m instanceof MimeTypeArray].map(String).join()
        """) == "0,null,null,undefined,undefined,0,0,null,null,0,true,true,true,true")
    }

    // MARK: - How it behaves

    @Test func itIsOneReadOnlyObject() {
        #expect(runtime().evaluate("""
            var before = navigator; navigator = 1; navigator.userAgent = 'x'; navigator.language = 'x';
            [navigator === before, window.navigator === before, clientInformation === before, navigator instanceof Navigator, navigator.userAgent !== 'x', navigator.language !== 'x',
              Object.prototype.toString.call(navigator), Object.keys(navigator).length, 'userAgent' in navigator, 'serviceWorker' in navigator, 'oscpu' in navigator].join()
        """) == "true,true,true,true,true,true,[object Navigator],0,true,false,false")
    }

    @Test(arguments: [
        "new Navigator()", "new PluginArray()", "new MimeTypeArray()", "Navigator.prototype.userAgent", "Navigator.prototype.javaEnabled()", "navigator.plugins.item()",
        "navigator.plugins.namedItem()", "PluginArray.prototype.length",
    ])
    func wrongUsesThrow(code: String) {
        #expect(runtime().evaluate("var thrown = 'none'; try { \(code); } catch (error) { thrown = error.name; } thrown") == "TypeError")
    }

    @Test func aPageCanReplaceTheOldName() {
        #expect(runtime().evaluate("clientInformation = 5; [clientInformation, navigator instanceof Navigator].join()") == "5,true")
    }

    @Test func aFrameHasItsOwn() async throws {
        try await IframePage.open(.sameOrigin, files: ["/inner": "<iframe id=g></iframe>"]) { page in
            #expect(page.inner.evaluate("""
                var other = document.getElementById('g').contentWindow.navigator; [other !== navigator, other.userAgent === navigator.userAgent].join()
            """) == "true,true")
        }
    }

    // MARK: - Workers

    @Test func aWorkerHasASmallerOne() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var got, source = "var n = navigator; postMessage([n.userAgent, n.languages.join('+'), n.hardwareConcurrency, n.onLine, n.platform, n instanceof WorkerNavigator,"
                  + "['vendor', 'productSub', 'cookieEnabled', 'plugins', 'webdriver', 'maxTouchPoints', 'javaEnabled'].filter(function (name) { return name in n; }).length, typeof Navigator, typeof clientInformation].join('|'));";
                var w = new Worker(URL.createObjectURL(new Blob([source]))); w.onmessage = function (e) { got = e.data; };
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("got !== undefined") == true }))
            #expect(js.evaluate("got === [navigator.userAgent, navigator.languages.join('+'), navigator.hardwareConcurrency, true, 'MacIntel', true, 0, 'undefined', 'undefined'].join('|') ? 'same' : got") == "same")
        }
    }

    private func runtime() -> JSRuntime {
        return JSRuntime(frame: LayoutTestPage(html: "<p>x</p>", rules: "").frame)
    }
}
