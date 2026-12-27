@testable import Engine

// Runs code with a small page and a few helpers for writing down where a range is.
@MainActor
enum RangePage {
    static let html: String = "<html><head></head><body><div id=\"box\"><p id=\"p\">abcdef<b id=\"b\">bold</b>tail</p><!--note--><p id=\"q\">second</p></div><i id=\"far\">far</i></body></html>"
    private static let setup: String = """
        var [box, p, b, q, far] = ['box', 'p', 'b', 'q', 'far'].map(function (id) { return document.getElementById(id); });
        var t = p.firstChild, bold = b.firstChild, tail = p.lastChild, note = p.nextSibling, second = q.firstChild;
        function name(node) { return node === t ? 't' : node === bold ? 'bold' : node === tail ? 'tail' : node === note ? 'note' : node === second ? 'second' : node.id || node.nodeName; }
        function show(range) { return name(range.startContainer) + ',' + range.startOffset + '-' + name(range.endContainer) + ',' + range.endOffset; }
        function make(a, x, c, y) { var range = document.createRange(); range.setStart(a, x); range.setEnd(c, y); return range; }
        function html(fragment) { var holder = document.createElement('div'); holder.appendChild(fragment); return holder.innerHTML; }
        function caught(work) { try { work(); return 'none'; } catch (error) { return error.name; } }
        """

    static func value(_ code: String, html: String = html, rules: String = "") -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: rules)
        return withExtendedLifetime(page, {
            page.frame.setURL(WebURL("https://a.example/"))
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.run(script: "setup", code: setup)
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }
}
