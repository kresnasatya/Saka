import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct CharacterDataTests {
    // MARK: - Reading and changing the text

    // DOM §4.10
    @Test(arguments: [
        ("[t.length, c.length, new Text().length, new Text('😀').length]", "6,3,0,2"),
        ("[t.substringData(1, 2), t.substringData(4, 99), t.substringData(6, 1) === '', c.substringData(0, 1)]", "bc,ef,true,x"),
        ("t.appendData('gh'); c.appendData(5); t.appendData(null); [t.data, c.data]", "abcdefghnull,xyz5"),
        ("t.insertData(2, '-'); t.insertData(0, '<'); t.insertData(8, '>'); t.data", "<ab-cdef>"),
        ("t.deleteData(1, 2); t.data", "adef"), ("t.deleteData(3, 99); t.data", "abc"), ("t.deleteData(6, 1); t.data", "abcdef"),
        ("t.replaceData(1, 3, 'X'); t.data", "aXef"), ("t.replaceData(0, 99, ''); t.data === ''", "true"),
        ("t.substringData(1, -1)", "bcdef"), ("t.substringData(4294967297, 1)", "b"), ("t.substringData(1.9, '2')", "bc"), ("t.substringData('x', 1)", "a"),
        ("[t.appendData('g'), t.insertData(0, ''), t.deleteData(0, 0), t.replaceData(0, 0, '')].every(function (value) { return value === undefined; })", "true"),
        ("t.appendData('<b>'); p.innerHTML", "abcdef&lt;b&gt;<!--xyz-->"),
    ])
    func theTextChanges(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    @Test(arguments: [
        ("t.substringData(7, 0)", "IndexSizeError"), ("t.insertData(7, 'a')", "IndexSizeError"), ("t.deleteData(-1, 1)", "IndexSizeError"), ("t.replaceData(7, 0, 'a')", "IndexSizeError"),
        ("t.splitText(7)", "IndexSizeError"), ("t.appendData()", "TypeError"), ("t.substringData(0)", "TypeError"), ("t.insertData(0)", "TypeError"), ("t.deleteData(0)", "TypeError"),
        ("t.replaceData(0, 1)", "TypeError"), ("t.splitText()", "TypeError"), ("CharacterData.prototype.appendData.call({}, 'a')", "TypeError"),
        ("CharacterData.prototype.appendData.call(p, 'a')", "TypeError"), ("Text.prototype.splitText.call(c, 0)", "TypeError"), ("CharacterData.prototype.length", "TypeError"),
    ])
    func whatIsRefusedChangesNothing(code: String, expected: String) {
        #expect(Self.value(of: "var name = 'none'; try { \(code); } catch (error) { name = error.name; } [name, t.data, p.childNodes.length]") == "\(expected),abcdef,2")
    }

    // MARK: - Splitting

    // DOM §4.11
    @Test(arguments: [
        ("var n = t.splitText(2); [t.data, n.data, n instanceof Text, t.nextSibling === n, n.nextSibling === c, p.childNodes.length]", "ab,cdef,true,true,true,3"),
        ("var n = t.splitText(6); [t.data, n.data === '', p.childNodes.length]", "abcdef,true,3"), ("var n = t.splitText(0); [t.data === '', n.data]", "true,abcdef"),
        ("var alone = new Text('abc'), n = alone.splitText(1); [alone.data, n.data, n.parentNode, alone.nextSibling]", "a,bc,,"),
        ("t.splitText(2).splitText(2); [t.wholeText, t.nextSibling.wholeText, p.lastChild.previousSibling.wholeText]", "abcdef,abcdef,abcdef"),
        ("p.appendChild(new Text('after')); [t.wholeText, p.lastChild.wholeText, new Text('x').wholeText]", "abcdef,after,x"),
        ("['splitText' in c, 'wholeText' in c]", "false,false"),
    ])
    func textIsSplit(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // MARK: - What others notice

    // DOM §4.10 "replace data"
    @Test(arguments: [
        ("t.appendData('g')", "characterData:abcdef"), ("t.replaceData(1, 2, 'X')", "characterData:abcdef"), ("t.deleteData(0, 0)", "characterData:abcdef"),
        ("t.splitText(2)", "childList:null|characterData:abcdef"),
    ])
    func eachChangeIsOneRecord(code: String, expected: String) {
        #expect(Self.value(of: """
            var o = new MutationObserver(function () {}); o.observe(p, { subtree: true, childList: true, characterData: true, characterDataOldValue: true });
            \(code); o.takeRecords().map(function (record) { return record.type + ':' + record.oldValue; }).join('|')
        """) == expected)
    }

    @Test func theNewTextIsLaidOut() async throws {
        try await ScriptedSite(files: ["/": "<body><span id=\"s\">a</span></body>"]).open { tab in
            let width: String = "document.getElementById('s').getBoundingClientRect().width"
            tab.rootFrame.settleLayout()
            let before: Double = try #require(tab.rootFrame.js.evaluate(width))
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('s').firstChild.appendData('aaaa')")
            tab.rootFrame.settleLayout()
            let after: Double = try #require(tab.rootFrame.js.evaluate(width))
            #expect(before > 0 && after > before * 4)
        }
    }

    // MARK: - Helpers

    private static func value(of code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p id=\"p\">abcdef<!--xyz--></p>", rules: "")
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.engine.setGlobal("__code", .string(code))
            return js.evaluate("var p = document.getElementById('p'), t = p.firstChild, c = p.childNodes[1]; String((0, eval)(__code))")
        })
    }
}
