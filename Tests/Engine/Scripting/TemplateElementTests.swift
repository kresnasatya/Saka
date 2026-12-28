import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.12.3
@Suite(.serialized)
@MainActor
struct TemplateElementTests {
    private static let html: String = "<body><div id=\"d\"><template id=\"t\"><p id=\"in\" class=\"k\">a</p><script>window.ran = (window.ran || 0) + 1;</script></template></div></body>"

    // MARK: - Contents

    @Test(arguments: [
        ("[t.content instanceof DocumentFragment, t.content === t.content, t.content.childNodes.length, t.childNodes.length, t.content.nodeType]", "true,true,2,0,11"),
        ("[document.getElementById('in'), document.querySelector('.k'), document.querySelectorAll('p').length, document.scripts.length, window.ran, window['in']].map(String)", "null,null,0,0,undefined,undefined"),
        ("[t.content.getElementById('in').textContent, t.content.querySelector('.k').id, t.content.children.length, t.content.firstChild.parentNode === t.content, t.content.parentNode, t.content.isConnected]", "a,in,2,true,,false"),
        ("[t.content.ownerDocument === document, t.content.ownerDocument instanceof Document, t.content.firstChild.ownerDocument === t.content.ownerDocument, t.ownerDocument === document, document.createElement('template').content.ownerDocument === t.content.ownerDocument]", "false,true,true,true,true"),
        ("t.innerHTML", "<p id=\"in\" class=\"k\">a</p><script>window.ran = (window.ran || 0) + 1;</script>"),
        ("t.innerHTML = '<td>x</td><td>y</td>'; [t.content.childNodes.length, t.childNodes.length, t.innerHTML, d.innerHTML]", "2,0,<td>x</td><td>y</td>,<template id=\"t\"><td>x</td><td>y</td></template>"),
        ("var c = t.content; t.innerHTML = ''; [c === t.content, c.childNodes.length]", "true,0"),
        ("t.append('own'); [t.childNodes.length, t.content.childNodes.length, t.textContent]", "1,2,own"),
        ("var n = document.createElement('template'); n.content.append('x'); [n.outerHTML, n.content.childNodes.length]", "<template>x</template>,1"),
        ("d.innerHTML = '<template><b>q</b></template>'; [d.firstChild.content.firstChild.tagName, d.querySelector('b')]", "B,"),
        ("['content' in t, 'content' in d, Object.getOwnPropertyDescriptor(HTMLTemplateElement.prototype, 'content').set]", "true,false,"),
        ("var name; try { t.content.append(t); } catch (error) { name = error.name; } name", "HierarchyRequestError"),
        ("var name; try { HTMLTemplateElement.prototype.content; } catch (error) { name = error.name; } name", "TypeError"),
    ])
    func contentsAreAFragmentOfTheirOwn(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // MARK: - Copies

    @Test(arguments: [
        ("var c = t.cloneNode(true); [c.content.childNodes.length, c.content !== t.content, c.innerHTML === t.innerHTML]", "2,true,true"), ("t.cloneNode().content.childNodes.length", "0"),
        ("var f = document.importNode(t.content, true); [f.ownerDocument === document, f.firstChild.ownerDocument === document, f.childNodes.length, t.content.childNodes.length]", "true,true,2,2"),
        ("d.append(t.content.cloneNode(true)); [document.getElementById('in').ownerDocument === document, t.content.childNodes.length, window.ran]", "true,2,1"),
        ("d.append(t.content); [t.content.childNodes.length, document.querySelector('.k').id, window.ran]", "0,in,1"),
        ("t.innerHTML = '<script>window.ran = 5</' + 'script>'; d.append(document.importNode(t.content, true)); [window.ran, d.lastChild.tagName].map(String)", "undefined,SCRIPT"),
        ("d.innerHTML = '<template><script>window.ran = 5</' + 'script></template>'; d.append(d.firstChild.content.cloneNode(true)); [window.ran, d.lastChild.tagName].map(String)", "undefined,SCRIPT"),
        ("d.innerHTML = '<script>window.ran = 5</' + 'script>'; d.append(d.firstChild.cloneNode(true)); String(window.ran)", "undefined"),
    ])
    func contentsAreCopied(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // MARK: - What the page does not do

    @Test func aPageDoesNotUseTheContents() async throws {
        let html: String = "<body><p id=p>x</p><template><style>#p { width: 7px }</style><script>window.ran = 1</script><img src=/a.png><iframe src=/f></iframe></template><script>window.last = 1</script></body>"
        try await ScriptedSite(files: ["/": html]).open { tab in
            #expect(tab.rootFrame.js.evaluate("[window.ran, window.last, frames.length, document.styleSheets.length, document.images.length].map(String).join()") == "undefined,1,0,0,0")
            #expect(tab.rootFrame.js.evaluate("getComputedStyle(document.getElementById('p')).width") != "7px")
        }
    }

    @Test func nodesOfTheContentsKeepWhatAPageAdded() {
        #expect(Self.value(of: """
            t.content.firstChild.mark = 'kept';
            for (var i = 0; i < 3000; i++) document.createElement('i');
            'waiting'
        """, then: "t.content.firstChild.mark") == "kept")
    }

    // MARK: - Helpers

    private static func value(of code: String, then next: String? = nil) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setURL(WebURL("https://a.example/"))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return withExtendedLifetime(page, {
            let js: JSRuntime = page.frame.js
            js.engine.setGlobal("__code", .string(code))
            let first: String? = js.evaluate("var t = document.getElementById('t'), d = document.getElementById('d'); String((0, eval)(__code))")
            guard let next: String else { return first }
            js.sweepNodes()
            collectGarbage(js)
            return js.evaluate(next)
        })
    }
}
