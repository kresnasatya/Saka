import Testing

@testable import Engine

// HTML §13.2.6.4.7
@Suite
@MainActor
struct ClosingTagTests {
    @Test(arguments: [
        ("<ol><li>a<ol><li>x</ol><li>b</ol>", "<ol><li>a<ol><li>x</li></ol></li><li>b</li></ol>"),
        ("<ul><li>a<li>b</ul>c", "<ul><li>a</li><li>b</li></ul>c"),
        ("<ul><li><p>a<li>b</ul>", "<ul><li><p>a</p></li><li>b</li></ul>"),
        ("<ul><li>a<div><li>b</div></ul>", "<ul><li>a<div></div></li><li>b</li></ul>"),
        ("<ul><li>a<ul></li></ul>b</ul>", "<ul><li>a<ul></ul>b</li></ul>"),
        ("</li>a", "a"),
        ("<dl><dt>a<dd>b<dt>c<dd>d</dl>e", "<dl><dt>a</dt><dd>b</dd><dt>c</dt><dd>d</dd></dl>e"),
        ("<dl><dd><p>a<dt>b</dl>", "<dl><dd><p>a</p></dd><dt>b</dt></dl>"),
        ("<dl><dt>a</dd>b</dl>", "<dl><dt>ab</dt></dl>"),
    ])
    func listsCloseTheirOwnItems(html: String, expected: String) {
        #expect(body(html) == expected)
    }

    @Test(arguments: [
        ("<div><p>a</div>b", "<div><p>a</p></div>b"),
        ("<p>a<div>b</div>c</p>d", "<p>a</p><div>b</div>c<p></p>d"),
        ("<p>a<p>b", "<p>a</p><p>b</p>"),
        ("<p>a<span>b<p>c", "<p>a<span>b</span></p><p>c</p>"),
        ("</p>a", "a"),
        ("<p><button><p>a</button>b", "<p><button><p>a</p></button>b</p>"),
        ("<p>a<ul><li>b</ul>c", "<p>a</p><ul><li>b</li></ul>c"),
        ("<p>a<h2>b</h2>c", "<p>a</p><h2>b</h2>c"),
        ("<h1>a<h2>b</h2>c", "<h1>a</h1><h2>b</h2>c"),
        ("<h1>a</h2>b", "<h1>a</h1>b"),
        ("<p>a<hr>b", "<p>a</p><hr>b"),
        ("<p>a<pre>b</pre>c", "<p>a</p><pre>b</pre>c"),
        ("<p>a</section>b", "<p>ab</p>"),
    ])
    func aBlockClosesTheParagraphBeforeIt(html: String, expected: String) {
        #expect(body(html) == expected)
    }

    @Test(arguments: [
        ("<div>a</span>b</div>c", "<div>ab</div>c"),
        ("<div><span>a</div>b</span>c", "<div><span>a</span></div>bc"),
        ("<span><div>a</span>b</div>c", "<span><div>ab</div>c</span>"),
        ("<div>a</img>b</div>c", "<div>ab</div>c"),
        ("<div>a</input>b</br>c</div>d", "<div>ab<br>c</div>d"),
        ("<div>a</div></div></div>b", "<div>a</div>b"),
        ("<section><div>a</section>b</div>c", "<section><div>a</div></section>bc"),
        ("<div><x-a>b</div>c", "<div><x-a>b</x-a></div>c"),
        ("<object><p>a</object>b", "<object><p>a</p></object>b"),
        ("<div>a</body>b</div>c", "<div>ab</div>c"),
        ("<div>a</html>b", "<div>ab</div>"),
        ("<details><summary>a</details>b", "<details><summary>a</summary></details>b"),
        ("<center><p>a</center>b", "<center><p>a</p></center>b"),
        ("<label>a<input></label>b</label>c", "<label>a<input></label>bc"),
    ])
    func anEndTagClosesOnlyItsOwnElement(html: String, expected: String) {
        #expect(body(html) == expected)
    }

    @Test(arguments: [
        ("<select><option>a<option>b<optgroup label=x><option>c<optgroup label=y><option>d</select>e", "<select><option>a</option><option>b</option><optgroup label=\"x\"><option>c</option></optgroup><optgroup label=\"y\"><option>d</option></optgroup></select>e"),
        ("<select><option>a<select>b", "<select><option>a</option></select>b"),
        ("<option>a<option>b", "<option>a</option><option>b</option>"),
        ("<button>a<button>b</button>c", "<button>a</button><button>b</button>c"),
    ])
    func controlsCloseEachOther(html: String, expected: String) {
        #expect(body(html) == expected)
    }

    @Test(arguments: [
        ("<div><table><tbody><tr><td>a</div>b</td></tr></tbody></table>c</div>d", "<div><table><tbody><tr><td>ab</td></tr></tbody></table>c</div>d"),
        ("<table><tbody><tr><td>a<td>b<tr><td>c</table>d", "<table><tbody><tr><td>a</td><td>b</td></tr><tr><td>c</td></tr></tbody></table>d"),
        ("<table><thead><tr><th>a<tbody><tr><td>b<tfoot><tr><td>c</table>d", "<table><thead><tr><th>a</th></tr></thead><tbody><tr><td>b</td></tr></tbody><tfoot><tr><td>c</td></tr></tfoot></table>d"),
        ("<table><caption>a<tbody><tr><td>b</table>", "<table><caption>a</caption><tbody><tr><td>b</td></tr></tbody></table>"),
        ("<table><colgroup><col><col><tbody><tr><td>a</table>", "<table><colgroup><col><col></colgroup><tbody><tr><td>a</td></tr></tbody></table>"),
        ("<table><tbody><tr><td><table><tbody><tr><td>a<td>b</table>c<td>d</table>e", "<table><tbody><tr><td><table><tbody><tr><td>a</td><td>b</td></tr></tbody></table>c</td><td>d</td></tr></tbody></table>e"),
        ("<table><tbody><tr><td><p>a<td>b</table>", "<table><tbody><tr><td><p>a</p></td><td>b</td></tr></tbody></table>"),
        ("<table><tbody><tr><td><ul><li>a</td><td>b</table>", "<table><tbody><tr><td><ul><li>a</li></ul></td><td>b</td></tr></tbody></table>"),
    ])
    func partsOfATableCloseEachOther(html: String, expected: String) {
        #expect(body(html) == expected)
    }

    @Test(arguments: [
        ("<a href=x>a<a href=y>b</a>c", "<a href=\"x\">a</a><a href=\"y\">b</a>c"),
        ("<a href=x><div>a</a>b</div>c", "<a href=\"x\"></a><div><a href=\"x\">a</a>b</div>c"),
        ("<a href=x><b>a</a>b</b>c", "<a href=\"x\"><b>a</b></a><b>b</b>c"),
        ("<b><a href=x>a</b>b</a>c", "<b><a href=\"x\">a</a></b><a href=\"x\">b</a>c"),
        ("<b>a<i>b</b>c</i>d", "<b>a<i>b</i></b><i>c</i>d"),
        ("<b><p>a</b>b</p>c", "<b></b><p><b>a</b>b</p>c"),
        ("<b>1<i>2<p>3</b>4</i>5</p>6", "<b>1<i>2</i></b><i></i><p><i><b>3</b>4</i>5</p>6"),
        ("<b><div><div>a</b>b</div>c</div>d", "<b></b><div><b></b><div><b>a</b>b</div>c</div>d"),
        ("<div><b>a</div>", "<div><b>a</b></div>"),
        ("<b>a<table><tbody><tr><td>b</b>c</table>d</b>e", "<b>a<table><tbody><tr><td>bc</td></tr></tbody></table>d</b>e"),
        ("</b>a", "a"),
        ("<b>a</b></b>b", "<b>a</b>b"),
        ("<font color=red><p>a</font>b", "<font color=\"red\"></font><p><font color=\"red\">a</font>b</p>"),
        ("<b><span>a</b>b</span>c", "<b><span>a</span></b>bc"),
        ("<nobr>a<nobr>b</nobr>c", "<nobr>a</nobr><nobr>b</nobr>c"),
    ])
    func formattingEndsInsideOfBlocks(html: String, expected: String) {
        #expect(body(html) == expected)
    }

    @Test(arguments: [
        ("<form><div>a</form>b</div>c", "<form><div>ab</div></form>c"),
        ("<form>a<form>b</form>c</form>d", "<form>ab</form>cd"),
        ("</form>a", "a"),
        ("<div><form><p>a</form>b</div>c", "<div><form><p>a</p></form>b</div>c"),
    ])
    func aFormEndsAroundOpenElements(html: String, expected: String) {
        #expect(body(html) == expected)
    }

    @Test(arguments: [
        ("<div><svg><g><path></g></svg>a</div>b", "<div><svg><g><path></path></g></svg>a</div>b"),
        ("<svg>a<div>b</div>c", "<svg>a</svg><div>b</div>c"),
        ("<p>a<svg><g><li>b", "<p>a<svg><g></g></svg></p><li>b</li>"),
        ("<svg>a<font color=red>b", "<svg>a</svg><font color=\"red\">b</font>"), ("<svg><font>a</font></svg>b", "<svg><font>a</font></svg>b"),
        ("<svg><tr>a</tr></svg>b", "<svg><tr>a</tr></svg>b"),
        ("<svg><g></p>a", "<svg><g></g></svg><p></p>a"),
        ("<svg><foreignObject><div>a</div></foreignObject><g></g></svg>b", "<svg><foreignobject><div>a</div></foreignobject><g></g></svg>b"),
        ("<div><svg><g></div>a", "<div><svg><g></g></svg></div>a"),
        ("<svg><a><g></a><path></path></svg>b", "<svg><a><g></g></a><path></path></svg>b"),
        ("<svg><title>a</title><desc><p>b</desc></svg>c", "<svg><title>a</title><desc><p>bc</p></desc></svg>"),
        ("<svg><foreignObject><div>a<p>b</foreignObject></svg>c", "<svg><foreignobject><div>a<p>bc</p></div></foreignobject></svg>"),
        ("<math><mi>a</math>b", "<math><mi>a</mi></math>b"),
    ])
    func drawingsAndFormulasCloseTheirOwnElements(html: String, expected: String) {
        #expect(body(html) == expected)
    }

    @Test(arguments: [
        ("<ruby>a<rt>b<rt>c<rp>d</ruby>e", "<ruby>a<rt>b</rt><rt>c</rt><rp>d</rp></ruby>e"),
        ("<ruby>a<rb>b<rt>c<rtc>d<rt>e</ruby>f", "<ruby>a<rb>b</rb><rt>c</rt><rtc>d<rt>e</rt></rtc></ruby>f"),
    ])
    func rubyPartsCloseEachOther(html: String, expected: String) {
        #expect(body(html) == expected)
    }

    // HTML §13.2.6.4.4
    @Test func anEndTagBeforeTheBodyIsIgnored() {
        let dom: DOMTree = HTMLParser(body: "</div><title>a</title></p></div><meta name=x><p>b").parse()
        #expect(HTMLSerializer.inner(of: dom.ref(dom.root)) == "<head><title>a</title><meta name=\"x\"></head><body><p>b</p></body>")
    }

    // HTML §13.2.6.4.7 "table"
    @Test(arguments: [("", "<p>a<table></table>b</p>"), ("<!DOCTYPE html>", "<p>a</p><table></table>b")])
    func aTableStaysInTheParagraphOfAPageWithoutADoctype(doctype: String, expected: String) {
        #expect(body("<p>a<table></table>b", doctype: doctype) == expected)
    }

    @Test func deepPagesAreReadQuickly() {
        let depth: Int = 20_000
        let html: String = String(repeating: "<div>", count: depth) + "<p>a" + String(repeating: "</span></div>", count: depth) + "<i>b"
        let time: Duration = ContinuousClock().measure({ #expect(HTMLParser(body: html).parse().nodeCount == depth + 6) })
        #expect(time < .seconds(5))
    }

    // MARK: - Helpers

    private func body(_ html: String, doctype: String = "<!DOCTYPE html>") -> String {
        let dom: DOMTree = HTMLParser(body: doctype + html).parse()
        return dom.descendants(of: dom.root, tag: "body").first.map({ HTMLSerializer.inner(of: dom.ref($0)) }) ?? ""
    }
}
