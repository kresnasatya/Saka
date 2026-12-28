import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ShadowTreeResourceTests {
    private static let page: String = "<html><body><div id=host></div></body></html>"
    private static let attach: String = "var host = document.getElementById('host'), root = host.attachShadow({ mode: 'closed' });"

    // MARK: - Iframes

    @Test(arguments: IframePage.Child.allCases)
    func anIframeInsideLoadsAndTalksToThePage(child: IframePage.Child) async throws {
        try await ScriptedSite(files: ["/": Self.page, "/inner": IframePage.inner]).open { tab in
            let outer: JSRuntime = tab.rootFrame.js
            outer.run(script: "test", code: Self.attach + """
                var log = [], loads = 0, frame = document.createElement('iframe'); frame.onload = function () { loads++; }; frame.src = '\(child.rawValue)'; root.append(frame);
                addEventListener('message', function (event) { log.push(event.data + (event.source === frame.contentWindow)); });
            """)
            try #require(await ScriptedSite.wait({ tab.allFrames.count == 2 && !tab.isLoading && outer.evaluate("loads === 1") == true }))
            let inner: JSRuntime = try #require(tab.allFrames.first(where: { $0.links.parent == tab.rootFrameID })).js
            inner.run(script: "test", code: "onmessage = function (event) { event.source.postMessage('back ' + event.data, '*'); }; parent.postMessage('hello ', '*')")
            outer.run(script: "test", code: "frame.contentWindow.postMessage('ping ', '*')")
            try #require(await ScriptedSite.wait({ outer.evaluate("log.length === 2") == true }))
            #expect(outer.evaluate("log.sort().join()") == "back ping true,hello true")
        }
    }

    @Test func aClickReachesTheIframeInside() async throws {
        try await ScriptedSite(files: ["/": Self.page, "/inner": IframePage.inner]).open { tab in
            tab.rootFrame.js.run(script: "test", code: Self.attach + "root.innerHTML = '<iframe src=\"/inner\"></iframe>'")
            try #require(await ScriptedSite.wait({ tab.allFrames.count == 2 && !tab.isLoading }))
            let child: Frame = try #require(tab.allFrames.first(where: { $0.links.parent == tab.rootFrameID }))
            child.js.run(script: "test", code: "var clicks = 0; addEventListener('click', function () { clicks++; })")
            tab.browser?.advanceFrame()
            tab.click(x: 60, y: 60)
            #expect(child.js.evaluate("clicks") == 1)
        }
    }

    @Test func removingTheHostClosesTheIframe() async throws {
        try await ScriptedSite(files: ["/": Self.page, "/inner": IframePage.inner]).open { tab in
            tab.rootFrame.js.run(script: "test", code: Self.attach + "root.innerHTML = '<iframe src=\"/inner\"></iframe>'")
            try #require(await ScriptedSite.wait({ tab.allFrames.count == 2 && !tab.isLoading }))
            tab.rootFrame.js.run(script: "test", code: "host.remove()")
            #expect(await ScriptedSite.wait({ tab.allFrames.count == 1 }))
        }
    }

    // MARK: - Scripts and stylesheets

    @Test func aScriptRunsWhenItsHostIsInThePage() async throws {
        try await ScriptedSite(files: ["/": Self.page, "/ran.js": "ran.push('file')"]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var ran = [], loose = document.createElement('div'), root = loose.attachShadow({ mode: 'closed' });
                var script = document.createElement('script'); script.textContent = "ran.push('inline' + document.currentScript)"; root.append(script);
                var file = document.createElement('script'); file.src = '/ran.js'; root.append(file); ran.push('before'); document.body.append(loose);
            """)
            try #require(await ScriptedSite.wait({ js.evaluate("ran.length === 3") == true }))
            #expect(js.evaluate("ran.join()") == "before,inlinenull,file")
        }
    }
}
