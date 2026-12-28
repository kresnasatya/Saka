import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScriptSourceTests {
    @Test func everyScriptOfAPageIsNamedAfterItsAddress() async throws {
        let record: String = "(window.stacks = window.stacks || {})"
        let page: String = """
            <html><body><script src="/a.js"></script><script>
            \(record).inline = new Error('x').stack;
            setTimeout("stacks.timer = new Error('x').stack", 1);
            var added = document.createElement('script');
            added.src = '/b.js';
            document.body.appendChild(added);
            </script></body></html>
            """
        let site: ScriptedSite = ScriptedSite(
            path: "/scripts",
            files: [
                "/scripts": page, "/a.js": "\(record).external = new Error('x').stack",
                "/b.js": "\(record).added = new Error('x').stack",
            ]
        )
        try await site.open { tab in
            let js: JSRuntime = tab.rootFrame.js
            #expect(await ScriptedSite.wait({ js.evaluate("'timer' in stacks") == true }))
            for (kind, path) in [("external", "/a.js"), ("inline", "/scripts"), ("timer", "/scripts"), ("added", "/b.js")] {
                let stack: String = try #require(js.evaluate("stacks.\(kind)"))
                #expect(stack.contains("@https://\(tab.url.host)\(path):"), "\(kind): \(stack)")
            }
        }
    }
}
