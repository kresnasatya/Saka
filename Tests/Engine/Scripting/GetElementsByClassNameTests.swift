import Testing

@testable import Engine
@testable import TestSupport

// DOM §4.4 "list of elements with class names"
@Suite(.serialized)
@MainActor
struct GetElementsByClassNameTests {
    private static let body: String = """
        <div id="outer" class="box x"><p id="a" class="x y">x</p><!--x--><div id="inner" class="X"><p id="b" class="y&#10;x&#9;z">y</p></div></div><p id="c" class="xy">z</p><i id="d" class="é"></i>
        """

    @Test(arguments: [
        ("x", "outer,a,b"), ("X", "inner"), ("x y", "a,b"), ("y x", "a,b"), (#" \t\n\f\r x \r\n y "#, "a,b"), ("x x", "outer,a,b"), ("x missing", ""), ("", ""), (#" \n "#, ""),
        (".x", ""), ("*", ""), ("é", "d"), (#"e\u0301"#, ""), ("É", ""),
    ])
    func documentFindsElementsWithEveryClass(names: String, expected: String) {
        #expect(evaluate("ids(document.getElementsByClassName('\(names)'))") == expected)
    }

    @Test(arguments: [("x", "outer,a,inner,b"), ("X Y", "a,b"), ("é", "d"), ("É", "")])
    func anOldPageIgnoresTheCaseOfASCIILetters(names: String, expected: String) {
        #expect(evaluate("ids(document.getElementsByClassName('\(names)'))", doctype: "") == expected)
    }

    @Test(arguments: [
        ("ids(byID('outer').getElementsByClassName('x'))", "a,b"), ("ids(byID('a').getElementsByClassName('x'))", ""),
        ("document.documentElement.className = 'x'; [document.getElementsByClassName('x')[0] === document.documentElement, document.documentElement.getElementsByClassName('x').length]", "true,3"),
        ("var e = document.createElement('div'); e.innerHTML = '<b class=x></b>'; [e.getElementsByClassName('x').length, document.getElementsByClassName('x').length]", "1,3"),
        ("var e = document.createElement('div'); e.className = 'x'; e.getElementsByClassName('x').length", "0"),
    ])
    func theSearchCoversOnlyWhatIsBelow(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test(arguments: [
        ("byID('c').className = 'x'", "4"), ("byID('a').classList.remove('x')", "2"), ("byID('a').removeAttribute('class')", "2"), ("byID('inner').remove()", "2"),
        ("byID('c').innerHTML = '<b class=x></b>'", "4"), ("byID('a').id = 'q'", "3"),
    ])
    func theCollectionStaysLive(change: String, expected: String) {
        #expect(evaluate("var l = document.getElementsByClassName('x'), k = document.body.getElementsByClassName('x'); [l.length, k.length]; \(change); [l.length, k.length]") == "\(expected),\(expected)")
    }

    @Test(arguments: [
        ("var l = document.getElementsByClassName('x'); [l instanceof HTMLCollection, l.item(1).id, l.namedItem('b') === byID('b'), l.a === byID('a')]", "true,a,true,true"),
        ("byID('c').className = 'undefined null'; [document.getElementsByClassName(undefined).length, document.body.getElementsByClassName(null).length]", "1,1"),
        ("[Document, Element].map(function (c) { return c.prototype.getElementsByClassName.length; })", "1,1"),
        ("[function () { document.getElementsByClassName(); }, function () { document.body.getElementsByClassName(); }, function () { Document.prototype.getElementsByClassName.call({}, 'x'); }, function () { Element.prototype.getElementsByClassName.call({}, 'x'); }].map(nameOf)",
            "TypeError,TypeError,TypeError,TypeError"),
    ])
    func itFollowsTheInterface(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test(arguments: [
        ("", "2,1,0"), ("<!DOCTYPE html>", "1,1,0"),
    ])
    func anotherDocumentUsesItsOwnMode(doctype: String, expected: String) {
        #expect(evaluate("""
            var d = new DOMParser().parseFromString('\(doctype)<body><p class=only><b class=ONLY></b></p>', 'text/html');
            [d.getElementsByClassName('only').length, d.body.firstChild.getElementsByClassName('ONLY').length, document.getElementsByClassName('only').length]
        """) == expected)
    }

    private func evaluate(_ code: String, doctype: String = "<!DOCTYPE html>") -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: doctype + Self.body, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        js.run(script: "helper", code: IframePage.errorName + """
            ;function ids(list) { return Array.from(list).map(function (n) { return n.id; }).join(','); }
            function byID(id) { return document.getElementById(id); }
        """)
        js.run(script: "test", code: "var result = String((0, eval)(\(Self.quoted(code))));")
        return js.evaluate("result")
    }

    private static func quoted(_ code: String) -> String {
        return "\"" + code.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: "\\n") + "\""
    }
}
