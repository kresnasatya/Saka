import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FormSubmissionTests {
    private static let page: String = """
        <html><head><style>body, div { display: block; }</style></head><body><form id=f method=post action="/form-answer"><input name=a value="1 &amp; 2=3"><input type=hidden name="t k" value="ä+*"><input name=off value=x disabled>\
        <input value=nameless><input type=checkbox name=no><input type=checkbox name=yes checked><input type=submit name=other value=o><textarea name=area>line</textarea>\
        <select name=s><option value=1>one</option><option value=2 selected>two</option></select><button id=go name=how value=button>send</button><button id=plain type=button>plain</button></form></body></html>
        """
    private nonisolated static let body: String = "a=1+%26+2%3D3&t+k=%C3%A4%2B*&yes=on&area=line&s=2"

    // MARK: - Sending

    @Test(arguments: [
        ("f.submit()", FormSubmissionTests.body, 0), ("f.requestSubmit()", FormSubmissionTests.body, 1), ("f.requestSubmit(document.getElementById('go'))", FormSubmissionTests.body + "&how=button", 1),
    ])
    func aFormIsPosted(code: String, body: String, events: Int) async throws {
        try await Self.open { tab, server in
            tab.rootFrame.js.run(script: "test", code: "var f = document.getElementById('f'); f.addEventListener('submit', function () { console.log('submit'); }); \(code)")
            try #require(await ScriptedSite.wait({ server.requests.count == 2 && !tab.isLoading }))
            #expect(server.requests[1] == LocalPageServer.Request(method: "POST", body: body))
            #expect(server.heads[1].lowercased().contains("content-type: application/x-www-form-urlencoded"))
        }
    }

    @Test func getPutsTheEntriesInTheAddress() async throws {
        try await Self.open { tab, server in
            tab.rootFrame.js.run(script: "test", code: "var f = document.getElementById('f'); f.method = 'get'; f.action = '/form-answer?old=1#x'; f.submit()")
            try #require(await ScriptedSite.wait({ server.requests.count == 2 && !tab.isLoading }))
            #expect(server.requests[1].method == "GET")
            #expect(tab.url.toString().hasSuffix("/form-answer?" + Self.body))
        }
    }

    // HTML §4.10.22.4 and §4.10.22.6
    @Test func aScriptCanAddEntriesAndLineBreaksAreNormalized() async throws {
        try await Self.open { tab, server in
            tab.rootFrame.js.run(script: "test", code: """
                var f = document.getElementById('f'); f.innerHTML = '<input name=a value=1><input type=file name=doc>';
                f.addEventListener('formdata', function (event) { event.formData.append('b', 'x\\ny'); event.formData.append('c', new File(['z'], 'n.txt')); f.submit(); }); f.submit();
            """)
            try #require(await ScriptedSite.wait({ server.requests.count == 2 && !tab.isLoading }))
            #expect(server.requests[1].body == "a=1&doc=&b=x%0D%0Ay&c=n.txt")
        }
    }

    @Test func aRefusedSubmitSendsNothing() async throws {
        try await Self.open { tab, server in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var f = document.getElementById('f'), seen = []; f.onsubmit = function (event) { seen.push(event instanceof SubmitEvent, event.submitter && event.submitter.id, event.cancelable, event.isTrusted); return false; };
                f.requestSubmit(); f.requestSubmit(document.getElementById('go')); try { f.requestSubmit(document.body); } catch (error) { seen.push(error.name); } f.remove(); f.submit();
            """)
            try? await Task.sleep(nanoseconds: 50_000_000)
            #expect(server.requests.count == 1)
            #expect(js.evaluate("seen.join()") == "true,,true,true,true,go,true,true,TypeError")
        }
    }

    // MARK: - Buttons

    @Test func aButtonSendsItselfUnlessItIsPlain() async throws {
        try await Self.open { tab, server in
            for name: String in ["plain", "go"] {
                tab.browser?.advanceFrame()
                #expect(server.requests.count == 1)
                let js: JSRuntime = tab.rootFrame.js
                let x: Double = try #require(js.evaluate("document.getElementById('\(name)').getBoundingClientRect().left + 4"))
                let y: Double = try #require(js.evaluate("document.getElementById('\(name)').getBoundingClientRect().top + 4"))
                tab.click(x: x, y: y)
                try? await Task.sleep(nanoseconds: 20_000_000)
            }
            try #require(await ScriptedSite.wait({ server.requests.count == 2 && !tab.isLoading }))
            #expect(server.requests[1].body == Self.body + "&how=button")
        }
    }

    // MARK: - What a script sees

    @Test(arguments: [
        ("document.forms.length + document.forms[0].id", "1f"), ("f.elements.length + f.elements[0].name", "11a"), ("f.elements[0].form === f", "true"), ("new URL(f.action).pathname + f.method", "/form-answerpost"),
        ("document.createElement('form').method + document.createElement('form').name", "get"), ("document.createElement('form').action === location.href", "true"),
        ("CSS.escape('0a b#é') + CSS.escape('-') + CSS.escape('a-1_')", "\\30 a\\ b\\#é\\-a-1_"), ("CSS.supports('display', 'block') + ' ' + CSS.supports('(display: nonsense)') + CSS.supports('color: red')", "true falsetrue"),
        ("new SubmitEvent('submit', { submitter: document.body }).submitter === document.body && new SubmitEvent('submit').submitter === null", "true"), ("String(CSS)", "[object CSS]"),
    ])
    func scriptsCanLookAtForms(code: String, expected: String) async throws {
        try await Self.open { tab, _ in
            tab.rootFrame.js.run(script: "test", code: "var f = document.getElementById('f'); var result = String(\(code))")
            #expect(tab.rootFrame.js.evaluate("result") == expected)
        }
    }

    private static func open(_ check: (BrowserTab, LocalPageServer) async throws -> Void) async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .page(page))
        try await ServedPage.open(server, { tab in
            try await check(tab, server)
        })
    }
}
