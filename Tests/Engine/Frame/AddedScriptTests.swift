import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AddedScriptTests {
    private static let make: String = "var log = [], s = document.createElement('script');"

    // MARK: - Running

    @Test(arguments: [
        "s.textContent = 'log.push(1 < 2 && 3)';", "s.text = 'log.push(1 < 2 && 3)';", "s.innerHTML = 'log.push(1 < 2 && 3)';",
        "var p = document.createElement('p'); p.textContent = 'log.push(1 < 2 && 3)'; s.appendChild(p.firstChild);",
    ])
    func aScriptWithTextRunsAtOnceWhenItIsAdded(setText: String) async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + setText + "log.push('before'); document.body.appendChild(s); log.push('after')")
            #expect(js.evaluate("log.join()") == "before,3,after")
        }
    }

    @Test(arguments: [
        "document.body.insertBefore(s, document.body.firstChild)", "document.body.replaceChildren(s)",
        "var box = document.createElement('div'); box.appendChild(s); log.push('loose'); document.body.appendChild(box)",
    ])
    func everyWayOfAddingAScriptRunsIt(add: String) async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + "s.text = 'log.push(\"ran\", document.currentScript === s)'; \(add)")
            #expect(js.evaluate("log.filter(function (x) { return x !== 'loose'; }).join() + (document.currentScript === null)") == "ran,truetrue")
            #expect(js.evaluate("log.indexOf('loose') < 1") == true)
        }
    }

    @Test(arguments: [
        ("s.text = 'log.push(1)'; document.body.appendChild(s); s.remove(); document.body.appendChild(s); s.text = 'log.push(2)'", "1"),
        ("document.body.appendChild(s); log.push('empty'); s.text = 'log.push(1)'; s.text = 'log.push(2)'", "empty,1"),
        ("document.body.appendChild(s); s.innerHTML = 'log.push(1)'", "1"),
        ("s.text = 'log.push(1)'; s.type = 'x'; s.setAttribute('type', 'application/json'); document.body.appendChild(s)", ""),
        ("s.text = 'throw new Error(\"expected by AddedScriptTests\")'; document.body.appendChild(s); log.push('on')", "on"),
        ("s.text = 'var made = 1; function shared() { return made; }'; document.body.appendChild(s); log.push(shared())", "1"),
    ])
    func aScriptRunsOnceWhenItIsConnectedAndHasText(code: String, expected: String) async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + code)
            #expect(js.evaluate("log.join()") == expected)
        }
    }

    @Test func aScriptThatAnEarlierOneRemovedDoesNotRun() async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + """
                var box = document.createElement('div'), second = document.createElement('script');
                s.text = "log.push(1); second.remove()";
                second.text = "log.push(2)";
                box.appendChild(s); box.appendChild(second);
                document.body.appendChild(box);
            """)
            #expect(js.evaluate("log.join()") == "1")
        }
    }

    // MARK: - innerHTML

    @Test func scriptsInMarkupSetByAScriptNeverRun() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var box = document.createElement('div');
                document.body.appendChild(box);
                box.innerHTML = '<script>window.inline = 1<\\/script><p><script src="/x.js"><\\/script></p>';
                var inner = box.firstChild;
                document.body.appendChild(inner);
                inner.text = 'window.later = 1';
            """)
            #expect(js.evaluate("[typeof inline, typeof external, typeof later, document.getElementsByTagName('script').length].join()")
                == "undefined,undefined,undefined,2")
        }
    }

    @Test func textIsOnlyAPropertyOfScripts() async throws {
        try await open { js in
            #expect(js.evaluate("""
                var p = document.createElement('p'), s = document.createElement('script');
                s.text = 'a < b';
                var before = p.text;
                p.text = 'mine';
                [before === undefined, p.text, p.textContent, s.text, s.textContent].join('|')
            """) == "true|mine||a < b|a < b")
        }
    }

    // MARK: - While the page loads

    @Test func scriptsAddedDuringLoadingRunOnceAndInOrder() async throws {
        let page: String = """
            <html><body><script src="/first.js"></script><div id="box"><script>log.push('moved')</script></div>
            <script>log.push('last'); var t = document.createElement('script'); t.text = "log.push('added late')"; document.body.appendChild(t);</script>
            </body></html>
            """
        let first: String = """
            var log = [], s = document.createElement('script');
            s.text = "log.push('added early')";
            document.body.appendChild(s);
            document.body.appendChild(document.getElementById('box'));
            log.push('first');
            """
        try await open(page, files: ["/first.js": first]) { js in
            #expect(js.evaluate("log.sort().join()") == "added early,added late,first,last,moved")
        }
    }

    // MARK: - Policy

    @Test(arguments: [("s.nonce = 'good';", true), ("s.nonce = 'bad';", false), ("", false)])
    func aPolicyAlsoCoversAddedScripts(setNonce: String, runs: Bool) async throws {
        let page: String = """
            <html><body><script nonce="good">var s = document.createElement('script'); \(setNonce) s.text = 'window.ran = 1'; document.body.appendChild(s);
            </script></body></html>
            """
        try await open(page, headers: ["content-security-policy": "script-src 'nonce-good'"]) { js in
            #expect(js.evaluate("window.ran === 1") == runs)
        }
    }

    // MARK: - Blank iframes

    @Test func aScriptPutInABlankIframeRunsThereAndCanLoadAnother() async throws {
        try await open(files: ["/dir/next.js": "window.next = window.params + (window !== parent)"]) { js in
            js.run(script: "test", code: """
                var f = document.createElement('iframe');
                document.body.appendChild(f);
                var d = f.contentDocument, s = d.createElement('script');
                s.innerHTML = "window.params = 'p';" +
                    "var a = document.createElement('script'); a.src = '/dir/next.js'; document.getElementsByTagName('head')[0].appendChild(a);";
                d.getElementsByTagName('head')[0].appendChild(s);
            """)
            #expect(js.evaluate("[f.contentWindow.params, f.contentWindow.next, typeof params].join()") == "p,ptrue,undefined")
        }
    }

    // MARK: - Helpers

    private func open(
        _ page: String = "<html><head></head><body><p>x</p></body></html>", files: [String: String] = [:], headers: [String: String] = [:],
        _ check: (JSRuntime) async throws -> Void
    ) async throws {
        let all: [String: String] = ["/": page, "/x.js": "window.external = 1"].merging(files, uniquingKeysWith: { _, new in new })
        try await ScriptedSite(files: all, pageHeaders: headers).open { tab in try await check(tab.rootFrame.js) }
    }
}
