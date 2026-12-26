import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct URLTests {
    private func makeRuntime() -> JSRuntime {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return JSRuntime(frame: page.frame)
    }

    @Test func relativeURLResolvesAgainstTheBase() {
        let js: JSRuntime = makeRuntime()
        let result: String? = js.evaluate("""
            var u = new URL('../img/a.png?w=2#top', 'https://example.com:8443/blog/post/');
            [u.href, u.protocol, u.host, u.hostname, u.port, u.pathname, u.search, u.hash, u.origin].join('|')
        """)
        #expect(result == "https://example.com:8443/blog/img/a.png?w=2#top|https:|example.com:8443|example.com|8443|/blog/img/a.png|?w=2|#top|https://example.com:8443")
    }

    @Test func defaultPortIsLeftOut() {
        let js: JSRuntime = makeRuntime()
        let result: String? = js.evaluate("var u = new URL('https://example.com/'); [u.host, u.port, u.origin, String(u)].join('|')")
        #expect(result == "example.com||https://example.com|https://example.com/")
    }

    @Test func absoluteInputIgnoresTheBase() {
        let js: JSRuntime = makeRuntime()
        let result: String? = js.evaluate("new URL('https://cdn.example.net/x.js', 'https://example.com/a/').href")
        #expect(result == "https://cdn.example.net/x.js")
    }

    @Test func unparseableInputThrowsTypeError() {
        let js: JSRuntime = makeRuntime()
        let result: String? = js.evaluate("""
            var names = [];
            try { new URL('not a url'); } catch (e) { names.push(e instanceof TypeError); }
            try { new URL('/a', 'also not a url'); } catch (e) { names.push(e instanceof TypeError); }
            names.join('|')
        """)
        #expect(result == "true|true")
    }

    @Test(arguments: [
        "'https://'", "'http://'", "'https:///'", "'https://?q'", "'https://#top'", "'https://:443/a'",
        "'https://', 'https://example.com/'", "'//', 'https://example.com/'", "'/a', 'https://'",
    ])
    func anAddressWithoutAHostThrowsTypeError(arguments: String) {
        let js: JSRuntime = makeRuntime()
        let result: String? = js.evaluate("""
            var outcome;
            try { outcome = new URL(\(arguments)).href; } catch (e) { outcome = String(e instanceof TypeError); }
            outcome
        """)
        #expect(result == "true")
    }

    @Test(arguments: [
        ("file:///tmp/a.html", "file:///tmp/a.html"), ("about:blank", "about:blank"), ("data:text/plain,x", "data:text/plain,x"),
        ("https:///example.com/a", "https://example.com/a"), ("https://example.com?q", "https://example.com/?q"),
    ])
    func addressesThatNeedNoHostOrHaveOneAreStillAccepted(input: String, expected: String) {
        let js: JSRuntime = makeRuntime()
        let result: String? = js.evaluate("new URL('\(input)').href")
        #expect(result == expected)
    }

    // MARK: - Changing a URL

    @Test(arguments: [
        ("u.search = 'x=1'", "https://a.example:81/p/q?x=1#h"), ("u.search = '?a b#c\\''", "https://a.example:81/p/q?a%20b%23c%27#h"), ("u.search = ''", "https://a.example:81/p/q#h"),
        ("u.hash = 'x y'", "https://a.example:81/p/q?k=v#x%20y"), ("u.hash = '#'", "https://a.example:81/p/q?k=v#"), ("u.hash = ''", "https://a.example:81/p/q?k=v"),
        ("u.pathname = 'z?1'", "https://a.example:81/z%3F1?k=v#h"), ("u.pathname = '/é'", "https://a.example:81/%C3%A9?k=v#h"),
        ("u.port = ''", "https://a.example/p/q?k=v#h"), ("u.port = 443", "https://a.example/p/q?k=v#h"), ("u.port = '90x'", "https://a.example:90/p/q?k=v#h"), ("u.port = 'x'", "https://a.example:81/p/q?k=v#h"),
        ("u.port = 70000", "https://a.example:81/p/q?k=v#h"), ("u.hostname = 'b.example'", "https://b.example:81/p/q?k=v#h"), ("u.hostname = ''", "https://a.example:81/p/q?k=v#h"),
        ("u.host = 'b.example:5/x'", "https://b.example:5/p/q?k=v#h"), ("u.host = 'b.example'", "https://b.example:81/p/q?k=v#h"), ("u.protocol = 'http'", "http://a.example:81/p/q?k=v#h"),
        ("u.protocol = 'data:'", "https://a.example:81/p/q?k=v#h"), ("u.origin = 'x'", "https://a.example:81/p/q?k=v#h"), ("u.href = 'http://c.example'", "http://c.example/"),
    ])
    func eachPartChangesTheAddress(code: String, expected: String) {
        let js: JSRuntime = makeRuntime()
        #expect(js.evaluate("var u = new URL('https://a.example:81/p/q?k=v#h'); \(code); [u.href, String(u) === u.href, JSON.stringify(u) === JSON.stringify(u.href), new URL(u.href).href === u.href].join(' ')")
            == expected + " true true true")
    }

    @Test func aWrongAddressChangesNothing() {
        let js: JSRuntime = makeRuntime()
        #expect(js.evaluate("var u = new URL('https://a.example/'), name; try { u.href = 'nothing'; } catch (error) { name = error.name; } name + u.href + u.host") == "TypeErrorhttps://a.example/a.example")
    }

    @Test func addressesCanBeTriedWithoutAnError() {
        let js: JSRuntime = makeRuntime()
        #expect(js.evaluate("[URL.canParse('x'), URL.canParse('x', 'https://a.example/'), URL.parse('x'), URL.parse('x', 'https://a.example/').href].map(String).join()") == "false,true,null,https://a.example/x")
    }

    @Test(arguments: [
        ("https://a.example/a b?c d'#e f", "https://a.example/a%20b?c%20d%27#e%20f"), ("https://a.example/%20?%#%", "https://a.example/%20?%#%"), ("https://a.example/?", "https://a.example/?"),
        ("data:text/plain,a b", "data:text/plain,a b"),
    ])
    func unusualCharactersAreEncoded(input: String, expected: String) {
        let js: JSRuntime = makeRuntime()
        #expect(js.evaluate("new URL(\"\(input)\").href") == expected)
    }

    @Test(arguments: ["URL('https://a.example/')", "new URL()", "URL.prototype.href", "URL.canParse()"])
    func wrongUsesThrow(code: String) {
        let js: JSRuntime = makeRuntime()
        #expect(js.evaluate("var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == "TypeError")
    }

    @Test func turbopackCanSubclassAndCopyAURL() {
        let js: JSRuntime = makeRuntime()
        let result: String? = js.evaluate("""
            var R = function () {}; R.prototype = URL.prototype;
            var copied = [];
            for (var key in new URL('https://example.com/a')) copied.push(key);
            [new R() instanceof URL, copied.indexOf('href') !== -1, copied.indexOf('pathname') !== -1].join('|')
        """)
        #expect(result == "true|true|true")
    }
}
