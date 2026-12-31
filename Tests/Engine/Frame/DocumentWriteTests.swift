import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DocumentWriteTests {
    private static let frame: String = "var log = [], f = document.createElement('iframe'); document.body.appendChild(f); var w = f.contentWindow, d = f.contentDocument;"

    // MARK: - Into a blank iframe

    @Test func aPageFillsABlankIframe() async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + "log.push(d.open() === d, d.write('<!DOCTYPE html><title>T</title><p id=p>a</p>') === undefined, d.close() === undefined);")
            #expect(js.evaluate("[log.join(), d === f.contentDocument, d.title, d.getElementById('p').textContent, d.compatMode, d.querySelectorAll('html, head, body').length].join('|')") == "true,true,true|true|T|a|CSS1Compat|3")
        }
    }

    @Test func writtenScriptsRunInTheIframe() async throws {
        try await open(files: ["/x.js": "log.push('file')"]) { js in
            js.run(script: "test", code: Self.frame + "w.log = log; d.write('<script>log.push(document === top.d)</scr' + 'ipt><script src=\"/x.js\"></scr' + 'ipt>'); d.close();")
            #expect(js.evaluate("log.join()") == "true,file")
        }
    }

    @Test func aTrustedTextIsTakenAsItIs() async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + "d.write(trustedTypes.createPolicy('p', { createHTML: function (s) { return s; } }).createHTML('<b>x</b>'), 5, null); d.close();")
            #expect(js.evaluate("d.body.innerHTML") == "<b>x</b>5null")
        }
    }

    // MARK: - In parts

    @Test(arguments: [
        (["<p id=a>o", "ne</p>", "<p>two</p>"], "<p id=\"a\">one</p><p>two</p>"), (["<di", "v cla", "ss=x>a</di", "v>b"], "<div class=\"x\">a</div>b"),
        (["<ul><li>1", "<li>2", "</ul>x"], "<ul><li>1</li><li>2</li></ul>x"), (["a &am", "p; b"], "a &amp; b"), (["x<!-- a", " b --", ">c"], "x<!-- a b -->c"),
        (["<table><tr><td>1", "</table>2"], "<table><tbody><tr><td>1</td></tr></tbody></table>2"), (["", "x", ""], "x"),
        (["<p>a</p>b", "c", "<i>d</i>", "</i>e"], "<p>a</p>bc<i>d</i>e"), (["<p>a</p>\n", "\n<p>b</p> &am", "p;"], "<p>a</p>\n\n<p>b</p> &amp;"),
        (["<b>a</b><p>1</p><b>x", "<p>2</p>", "</b>y"], "<b>a</b><p>1</p><b>x<p>2</p></b>y"), (["<form>a</form><p>1", "<form><input>", "</form>2"], "<form>a</form><p>1</p><form><input></form>2"),
    ])
    func partsGiveTheSameAsTheWhole(parts: [String], expected: String) async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + "\(parts).forEach(function (part) { d.write(part); }); d.close();")
            #expect(js.evaluate("d.body.innerHTML") == expected)
        }
    }

    @Test func nodesStayTheSameWhileMoreIsWritten() async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + "d.write('<div id=a><p>1'); var a = d.getElementById('a'), p = a.firstChild; a.title = 'mine'; d.write('2</p><p>3</p></div><i>4</i>'); d.close();")
            #expect(js.evaluate("[d.getElementById('a') === a, a.firstChild === p, a.title, d.body.textContent].join()") == "true,true,mine,1234")
        }
    }

    @Test func aNodeThatAScriptTookAwayDoesNotComeBack() async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + "d.write('<p id=a>1</p><p>2</p>'); d.getElementById('a').remove(); d.write('<p>3</p>'); d.close();")
            #expect(js.evaluate("d.body.innerHTML") == "<p>2</p><p>3</p>")
        }
    }

    @Test func aScriptWrittenInPartsRunsOnceWhenItIsWhole() async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + "w.log = log; d.write('<script>log.push('); log.push('before'); d.write('1)</scr'); d.write('ipt><p>x</p>'); d.write('<p>y</p>'); d.close();")
            #expect(js.evaluate("log.join()") == "before,1")
        }
    }

    @Test func aScriptThatNeverEndsDoesNotRun() async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + "w.log = log; d.write('<script>log.push(1)'); d.close();")
            #expect(js.evaluate("log.length") == 0)
        }
    }

    @Test func aWriteFromALoadEventInTheMiddleOfAWriteIsKept() async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + "d.write('<iframe onload=\"document.write(\\'<i>2</i>\\')\"></iframe><i>1</i>'); d.write('<i>3</i>'); d.write('<i>4</i>'); d.close();")
            #expect(js.evaluate("Array.from(d.querySelectorAll('i')).map(function (i) { return i.textContent; }).join()") == "1,2,3,4")
        }
    }

    @Test func writelnAddsALineBreak() async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + "d.writeln('<pre>a', 'b'); d.write('c</pre>'); d.close();")
            #expect(js.evaluate("d.querySelector('pre').textContent") == "ab\nc")
        }
    }

    // MARK: - While the page loads

    @Test func aScriptOfThePageWritesBehindItself() async throws {
        let body: String = "<p>1</p><script id=s>document.write('<p>2'); document.write('</p><p>3</p>');</script><p>4</p>"
        try await open(body) { js in
            #expect(js.evaluate("Array.from(document.querySelectorAll('p')).map(function (p) { return p.textContent; }).join()") == "1,2,3,4")
            #expect(js.evaluate("[document.getElementById('s').nextSibling.textContent, document.readyState].join()") == "2,complete")
        }
    }

    @Test func aWrittenScriptWritesBehindItselfToo() async throws {
        let body: String = "<script>document.write('<i>1</i><script>document.write(\"<i>2</i>\")</scr' + 'ipt><i>3</i>'); document.write('<i>4</i>');</script><i>5</i>"
        try await open(body) { js in
            #expect(js.evaluate("Array.from(document.querySelectorAll('i')).map(function (i) { return i.textContent; }).join()") == "1,2,3,4,5")
        }
    }

    @Test func aWrittenFileIsLoadedAndRuns() async throws {
        let body: String = "<script>var log = []; document.write('<script src=\"/x.js\"></scr' + 'ipt>'); log.push('after');</script>"
        try await open(body, files: ["/x.js": "log.push('file'); document.write('<b>x</b>')"]) { js in
            #expect(js.evaluate("[log.join(), document.querySelector('b').textContent].join()") == "file,after,x")
        }
    }

    @Test func aWrittenStyleCounts() async throws {
        try await open("<p>x</p><script>document.write('<style>p { color: rgb(1, 2, 3) }</style>');</script>") { js in
            #expect(js.evaluate("getComputedStyle(document.querySelector('p')).color") == "rgb(1, 2, 3)")
        }
    }

    @Test func openingAPageThatLoadsDoesNothing() async throws {
        try await open("<p id=p>x</p><script>var same = document.open() === document; document.close();</script>") { js in
            #expect(js.evaluate("[same, document.getElementById('p').textContent].join()") == "true,x")
        }
    }

    // HTML §8.4.3: a file that is not part of the page as it was sent must not wipe the page away.
    @Test func aFileAddedByAScriptWritesNothing() async throws {
        try await open("<p id=p>x</p>", files: ["/x.js": "var ran = true; document.write('gone')"]) { js in
            js.run(script: "test", code: "var s = document.createElement('script'); s.src = '/x.js'; document.body.appendChild(s);")
            #expect(js.evaluate("[ran, document.getElementById('p').textContent, document.body.textContent.indexOf('gone')].join()") == "true,x,-1")
        }
    }

    // MARK: - After the page has loaded

    // HTML §8.4.1
    @Test func writingToAFinishedPageReplacesIt() async throws {
        try await open("<p id=p>x</p>") { js in
            js.run(script: "test", code: """
                var heard = 0, old = document.getElementById('p'), page = document; addEventListener('x', function () { heard++; }); document.addEventListener('x', function () { heard++; }); document.documentElement.lang = 'en';
                document.write('<b>new</b>'); document.dispatchEvent(new Event('x', { bubbles: true })); dispatchEvent(new Event('x'));
            """)
            #expect(js.evaluate("[document.body.innerHTML, old.isConnected, heard, document === page, document.documentElement.lang, document.readyState].join('|')") == "<b>new</b>|false|0|true||loading")
        }
    }

    @Test func aClosedPageIsWrittenAnew() async throws {
        try await open("<p>x</p>") { js in
            js.run(script: "test", code: "document.write('a'); document.close(); document.write('b'); document.close(); document.close();")
            #expect(js.evaluate("document.body.innerHTML") == "b")
        }
    }

    @Test func aWrittenPageSendsItsEvents() async throws {
        try await open { js in
            js.run(script: "test", code: Self.frame + """
                f.onload = function () { log.push('frame'); }; d.open(); log.push(d.readyState);
                d.addEventListener('DOMContentLoaded', function () { log.push('parsed ' + d.readyState); }); w.addEventListener('load', function () { log.push('load ' + d.readyState); });
                d.write('x'); d.close(); log.push(d.readyState);
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("log.length") == 5 }))
            #expect(js.evaluate("log.join()") == "loading,interactive,parsed interactive,load complete,frame")
        }
    }

    @Test func framesOfThePageGoAway() async throws {
        try await ScriptedSite(files: ["/": "<html><body><iframe></iframe></body></html>"]).open { tab in
            #expect(tab.allFrames.count == 2)
            tab.rootFrame.js.run(script: "test", code: "document.write('x'); document.close();")
            #expect(tab.allFrames.count == 1)
        }
    }

    @Test func aPageReplacedWhileItLoadsRunsNoMoreScripts() async throws {
        let body: String = "<script>var log = []; document.addEventListener('DOMContentLoaded', function () { log.push('parsed'); document.write('<i>new</i>'); }); addEventListener('load', function () { log.push('load'); });</script>"
        try await open(body) { js in
            #expect(js.evaluate("[log.join(), document.body.innerHTML, document.readyState].join('|')") == "parsed|<i>new</i>|loading")
        }
    }

    // MARK: - Refused

    @Test func aDocumentThatIsNotShownCannotBeWritten() async throws {
        try await open { js in
            js.run(script: "test", code: IframePage.errorName + "; var other = document.implementation.createHTMLDocument('');")
            #expect(js.evaluate("[nameOf(function () { other.write('x'); }), nameOf(function () { other.open(); }), nameOf(function () { Document.prototype.write.call({}, 'x'); }), nameOf(function () { document.write(Symbol('s')); })].join()")
                == "NotSupportedError,NotSupportedError,TypeError,TypeError")
            #expect(js.evaluate("document.querySelector('body') !== null") == true)
        }
    }

    private func open(_ body: String = "", files: [String: String] = [:], _ check: (JSRuntime) async throws -> Void) async throws {
        let page: [String: String] = ["/": "<html><head></head><body>\(body)</body></html>"]
        try await ScriptedSite(files: page.merging(files, uniquingKeysWith: { _, new in new })).open { tab in try await check(tab.rootFrame.js) }
    }
}
