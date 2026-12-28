import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NodeNormalizeTests {
    // DOM §4.4 "normalize()"
    @Test(arguments: [
        ("p.append('a', 'b', 'c'); var first = p.firstChild; p.normalize(); [p.childNodes.length, p.firstChild.data, p.firstChild === first]", "1,abc,true"),
        ("p.append('', 'a', '', '', 'b', ''); p.normalize(); [p.childNodes.length, p.firstChild.data]", "1,ab"),
        ("p.append('', ''); p.normalize(); p.childNodes.length", "0"),
        ("p.append('a', document.createComment('c'), 'b', 'd', document.createElement('i'), 'e'); p.normalize(); p.childNodes.length + p.innerHTML", "5a<!--c-->bd<i></i>e"),
        ("var i = document.createElement('i'), b = document.createElement('b'); b.append('', 'y', 'z'); i.append('w', 'x', b, 'q'); p.append(i); p.normalize(); [i.childNodes.length, b.childNodes.length, i.firstChild.data, b.firstChild.data]", "3,1,wx,yz"),
        ("var f = document.createDocumentFragment(); f.append('a', 'b'); f.normalize(); f.childNodes.length", "1"),
        ("p.append('a', 'b'); p.firstChild.normalize(); p.childNodes.length", "2"), ("p.normalize()", "undefined"),
        ("p.append('a', 'b'); document.normalize(); p.childNodes.length", "1"), ("p.append('a', 'b'); p.cloneNode(true).normalize(); p.childNodes.length", "2"),
        ("var name; try { Node.prototype.normalize.call({}); } catch (error) { name = error.name; } name", "TypeError"),
    ])
    func neighbouringTextsBecomeOne(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // DOM §4.4 "normalize()", steps 5 and 6
    @Test(arguments: [
        ("r.setStart(p.childNodes[1], 1); r.setEnd(p.childNodes[2], 2)", "true,3,true,6"), ("r.setStart(p, 1); r.setEnd(p, 2)", "true,2,true,4"), ("r.setStart(p.childNodes[0], 1); r.setEnd(p, 3)", "true,1,false,1"),
        ("r.setStart(p, 0); r.setEnd(p.childNodes[0], 2)", "false,0,true,2"),
    ])
    func rangesFollowTheText(code: String, expected: String) {
        #expect(Self.value(of: """
            p.append('ab', 'cd', 'ef'); var r = document.createRange(); \(code); p.normalize();
            [r.startContainer === p.firstChild, r.startOffset, r.endContainer === p.firstChild, r.endOffset]
        """) == expected)
    }

    @Test func eachChangeIsRecorded() {
        #expect(Self.value(of: """
            p.append('a', 'b', '', 'c'); var o = new MutationObserver(function () {}); o.observe(p, { childList: true, characterData: true, subtree: true }); p.normalize();
            o.takeRecords().map(function (r) { return r.type + r.removedNodes.length; })
        """) == "characterData0,childList1,childList1,childList1")
    }

    @Test func manyTextsAreJoinedQuickly() {
        let clock: ContinuousClock = ContinuousClock()
        let time: Duration = clock.measure({
            #expect(Self.value(of: "for (var i = 0; i < 1000; i++) { var s = document.createElement('i'); s.append('a', 'b'); p.append(s); } p.normalize(); p.textContent.length") == "2000")
        })
        #expect(time < .seconds(5))
    }

    // MARK: - baseURI

    // DOM §4.4 "baseURI"
    @Test(arguments: [
        ("[document.baseURI, p.baseURI, new Text('a').baseURI, document.createElement('i').baseURI, 'baseURI' in Node.prototype]", "https://a.example/b/c?d,https://a.example/b/c?d,https://a.example/b/c?d,https://a.example/b/c?d,true"),
        ("document.implementation.createHTMLDocument('').baseURI", "https://a.example/b/c?d"), ("document.baseURI = 'x'; document.baseURI", "https://a.example/b/c?d"),
        ("var name; try { Node.prototype.baseURI; } catch (error) { name = error.name; } name", "TypeError"),
    ])
    func eachNodeKnowsTheAddressOfItsDocument(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // MARK: - Helpers

    private static func value(of code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=\"p\"></p>", rules: "")
        page.frame.setURL(WebURL("https://a.example/b/c?d"))
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.engine.setGlobal("__code", .string(code))
            return js.evaluate("var p = document.getElementById('p'); String((0, eval)(__code))")
        })
    }
}
