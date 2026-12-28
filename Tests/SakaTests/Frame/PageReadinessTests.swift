import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PageReadinessTests {
    @Test func aPageBecomesReadyInTheStandardOrder() async throws {
        let page: String = """
            <html><body><script>
            var log = [document.readyState];
            function note(name) { return function (event) { log.push([name, event.type, document.readyState].join(' ')); }; }
            window.onload = note('handler');
            window.addEventListener('load', function (event) { log.push(event.target === document, event.currentTarget === window, event.isTrusted); });
            window.addEventListener('DOMContentLoaded', note('window'));
            document.addEventListener('DOMContentLoaded', note('document'));
            document.addEventListener('load', note('never'));
            document.onreadystatechange = note('document');
            </script><script>log.push('second script ' + document.readyState);</script></body></html>
            """
        try await open(page) { tab in
            #expect(tab.rootFrame.js.evaluate("log.join('|')") == [
                "loading", "second script loading", "document readystatechange interactive", "document DOMContentLoaded interactive",
                "window DOMContentLoaded interactive", "document readystatechange complete", "handler load complete", "true", "true", "true",
            ].joined(separator: "|"))
        }
    }

    @Test func aListenerThatCrashesDoesNotStopThePageFromLoading() async throws {
        let page: String = """
            <html><body><script>
            var loaded = false;
            document.addEventListener('DOMContentLoaded', function () { throw new Error('expected by PageReadinessTests'); });
            document.onreadystatechange = function () { throw new Error('expected by PageReadinessTests'); };
            window.addEventListener('load', function () { loaded = true; });
            </script></body></html>
            """
        try await open(page) { tab in
            #expect(tab.rootFrame.js.evaluate("loaded + document.readyState") == "truecomplete")
        }
    }

    @Test func aPageWithoutScriptsIsComplete() async throws {
        try await open("<html><body></body></html>") { tab in
            #expect(tab.rootFrame.js.evaluate("document.readyState") == "complete")
        }
    }

    @Test func theNextPageStartsLoadingAgain() async throws {
        try await open("<html><body></body></html>") { tab in
            tab.load(WebURL("https://\(tab.url.host)/next"))
            #expect(await ScriptedSite.wait({ tab.rootFrame.js.evaluate("window.first + document.readyState") == "loadingcomplete" }))
        }
    }

    @Test func readyStateCannotBeSetByAPage() async throws {
        try await open("<html><body></body></html>") { tab in
            #expect(tab.rootFrame.js.evaluate("document.readyState = 'loading'; document.readyState") == "complete")
        }
    }

    private func open(_ page: String, _ check: (BrowserTab) async throws -> Void) async throws {
        try await ScriptedSite(files: [
            "/": page, "/next": "<html><body><script>window.first = document.readyState</script></body></html>",
        ]).open(check)
    }
}
