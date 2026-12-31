import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct BlobURLTests {
    private static let read: String = """
        function read(address, method) {
          var x = new XMLHttpRequest();
          x.open(method || 'GET', address, false);
          try { x.send(); } catch (error) { return error.name; }
          return [x.status, x.getResponseHeader('content-type'), x.getResponseHeader('content-length'), x.responseText].join('|');
        }

        """

    @Test func anAddressLeadsToTheBlobUntilItIsRevoked() async throws {
        try await open { js in
            js.run(script: "test", code: "var b = new Blob(['h\u{e9}'], { type: 'text/plain' }), one = URL.createObjectURL(b), two = URL.createObjectURL(b);")
            #expect(js.evaluate("one !== two && one.indexOf('blob:' + location.origin + '/') === 0 && new URL(one).origin === location.origin && new URL(one).href === one") == true)
            #expect(js.evaluate("read(one)") == "200|text/plain|3|h\u{e9}")
            #expect(js.evaluate("read(one + '#part')") == "200|text/plain|3|h\u{e9}")
            #expect(js.evaluate("read(one, 'POST')") == "NetworkError")
            #expect(js.evaluate("read(one + 'x')") == "NetworkError")
            #expect(js.evaluate("URL.revokeObjectURL(one); URL.revokeObjectURL(one); URL.revokeObjectURL('nonsense'); read(one)") == "NetworkError")
            #expect(js.evaluate("read(two)") == "200|text/plain|3|h\u{e9}")
        }
    }

    @Test(arguments: ["URL.createObjectURL()", "URL.createObjectURL({})", "URL.createObjectURL('x')", "URL.revokeObjectURL()"])
    func refuses(code: String) async throws {
        try await open { js in
            #expect(js.evaluate("nameOf(function () { \(code); })") == "TypeError")
        }
    }

    @Test func revokingDoesNotStopARequestThatHasStarted() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var address = URL.createObjectURL(new Blob(['kept'])), x = new XMLHttpRequest(), got;
                x.onloadend = function () { got = x.status + x.responseText; };
                x.open('GET', address); x.send(); URL.revokeObjectURL(address);
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("got === '200kept'") == true }))
        }
    }

    @Test func aScriptRunsFromABlob() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var ran = 0, s = document.createElement('script');
                s.src = URL.createObjectURL(new Blob(['ran = 5;'], { type: 'text/javascript' }));
                document.body.appendChild(s);
            """)
            #expect(js.evaluate("ran") == 5)
        }
    }

    @Test func aPolicyMustAllowBlobs() async throws {
        for (policy, expected) in [("connect-src 'self'", "NetworkError"), ("connect-src *", "NetworkError"), ("connect-src blob:", "200||1|x")] {
            try await open(headers: ["content-security-policy": policy]) { js in
                #expect(js.evaluate("read(URL.createObjectURL(new Blob(['x'])))") == expected)
            }
        }
    }

    @Test(arguments: [IframePage.Child.sameOrigin, .otherOrigin])
    func onlyPagesOfTheSameOriginCanUseIt(child: IframePage.Child) async throws {
        try await IframePage.open(child) { page in
            let address: String = try #require(page.outer.evaluate("var address = URL.createObjectURL(new Blob(['secret'])); address"))
            page.outer.run(script: "test", code: Self.read)
            page.inner.run(script: "test", code: Self.read)
            #expect(page.inner.evaluate("read('\(address)')") == (child == .sameOrigin ? "200||6|secret" : "NetworkError"))
            page.inner.run(script: "test", code: "URL.revokeObjectURL('\(address)')")
            #expect(page.outer.evaluate("read(address)") == (child == .sameOrigin ? "NetworkError" : "200||6|secret"))
        }
    }

    @Test func aSandboxedPageKeepsItsBlobsToItself() async throws {
        try await IframePage.open(.sameOrigin, attributes: #"sandbox="allow-scripts""#) { page in
            page.outer.run(script: "test", code: Self.read)
            page.inner.run(script: "test", code: Self.read)
            let address: String = try #require(page.inner.evaluate("var address = URL.createObjectURL(new Blob(['mine'])); address"))
            #expect(address.hasPrefix("blob:null/"))
            #expect(page.inner.evaluate("read(address) + new URL(address).origin") == "200||4|minenull")
            #expect(page.outer.evaluate("read('\(address)')") == "NetworkError")
        }
    }

    @Test func aLocalFileCannotReadTheBlobOfAnotherTab() throws {
        let pages: [LayoutTestPage] = (0..<2).map({ (_: Int) -> LayoutTestPage in
            let page: LayoutTestPage = LayoutTestPage(html: "<p>file</p>", rules: "")
            page.frame.setURL(WebURL("file:///tmp/a.html"))
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.run(script: "setUp", code: Self.read)
            return page
        })
        let address: String = try #require(pages[0].frame.js.evaluate("URL.createObjectURL(new Blob(['secret']))"))
        #expect(pages[0].frame.js.evaluate("read('\(address)')") == "200||6|secret")
        #expect(pages[1].frame.js.evaluate("read('\(address)')") == "NetworkError")
    }

    @Test func aPageThatIsGoneTakesItsAddressesWithIt() async throws {
        try await IframePage.open(.sameOrigin) { page in
            page.outer.run(script: "test", code: Self.read)
            let address: String = try #require(page.inner.evaluate("URL.createObjectURL(new Blob(['x']))"))
            #expect(page.outer.evaluate("read('\(address)')") == "200||1|x")
            page.outer.run(script: "test", code: "f.remove ? f.remove() : f.parentNode.removeChild(f)")
            #expect(await ScriptedSite.wait({ page.outer.evaluate("read('\(address)')") == "NetworkError" }))
        }
    }

    @Test func aBlobIsNotOpenedAsAPage() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "location.href = URL.createObjectURL(new Blob(['<p>other</p>'], { type: 'text/html' }))")
            #expect(await ScriptedSite.wait({ !tab.isLoading }))
            try await Task.sleep(nanoseconds: 50_000_000)
            #expect(tab.rootFrame.js === js)
            #expect(js.evaluate("document.getElementById('inner') !== null") == true)
        }
    }

    @Test func bytesAreKeptForImages() async throws {
        try await open { js in
            let address: String = try #require(js.evaluate("URL.createObjectURL(new Blob([new Uint8Array([0x89, 0, 0xff])], { type: 'image/png' }))"))
            let raw: (status: Int, headers: [String: String], data: Data, addresses: [WebURL]) = try await WebURL(address).requestRawBytes()
            #expect(raw.headers["content-type"] == "image/png" && raw.data == Data([0x89, 0, 0xff]))
        }
    }

    private func open(headers: [String: String] = [:], _ check: (JSRuntime) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": IframePage.inner], pageHeaders: headers).open { tab in
            tab.rootFrame.js.run(script: "setUp", code: IframePage.errorName + Self.read)
            try await check(tab.rootFrame.js)
        }
    }
}
