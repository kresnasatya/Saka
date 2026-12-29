import Testing

@testable import Engine

// HTML §13.2.4.3 and §13.2.6.4.7
@Suite
@MainActor
struct ActiveFormattingTests {
    @Test(arguments: [
        ("<p><b>one<p>two", "<p><b>one</b></p><p><b>two</b></p>"),
        ("<p><b>one</b><p>two", "<p><b>one</b></p><p>two</p>"),
        ("<p><b>one<p>two</b> three", "<p><b>one</b></p><p><b>two</b> three</p>"),
        ("<p><span>one<p>two", "<p><span>one</span></p><p>two</p>"),
        ("<p><b><i>a<p>b", "<p><b><i>a</i></b></p><p><b><i>b</i></b></p>"),
        ("<ul><li><a href=x>a</li><li>b</ul>c", "<ul><li><a href=\"x\">a</a></li><li><a href=\"x\">b</a></li></ul><a href=\"x\">c</a>"),
        ("<div><b>a</div> <div>b</b>c</div>", "<div><b>a</b></div><b> </b><div><b>b</b>c</div>"),
        ("<b>a<table><tr><td>b</table>c", "<b>a<table><tbody><tr><td>b</td></tr></tbody></table>c</b>"),
        ("<table><tr><td><b>a<td>b</table>c", "<table><tbody><tr><td><b>a</b></td><td>b</td></tr></tbody></table>c"),
        ("<x-a><b>a</x-a>b</b>c", "<x-a><b>a</b></x-a><b>b</b>c"),
        ("<em><strong>a</em></strong>b", "<em><strong>a</strong></em>b"),
        ("<span><b>a</span>b</b>c", "<span><b>a</b></span><b>b</b>c"),
        ("<p>a<b>b<div>c</b>d</div>e", "<p>a<b>b</b></p><div><b>c</b>d</div>e"),
        ("<p><b><b><b><b><b>a<p>b", "<p><b><b><b><b><b>a</b></b></b></b></b></p><p><b><b><b>b</b></b></b></p>"),
        ("<p><b class=x><b><b><b>a<p>b", "<p><b class=\"x\"><b><b><b>a</b></b></b></b></p><p><b class=\"x\"><b><b><b>b</b></b></b></b></p>"),
        ("<b>a<object>b</object>c<p>d", "<b>a<object>b</object>c<p>d</p></b>"),
        ("<b>a<object>b</b>c</object>d", "<b>a<object>bc</object>d</b>"),
        ("<p><b>a<p><textarea>b</textarea>c", "<p><b>a</b></p><p><textarea>b</textarea><b>c</b></p>"),
        ("<p><b>a<p><br>b", "<p><b>a</b></p><p><b><br>b</b></p>"),
        ("<p><b>a</p>\n<p>b", "<p><b>a</b></p><b>\n<p>b</p></b>"),
        ("<a href=x>a<table><tr><a href=y>b</table>c", "<a href=\"x\">a<a href=\"y\">b</a><table><tbody><tr></tr></tbody></table></a><a href=\"y\">c</a>"),
        ("<a href=x>a<div>b<a href=y>c</div>d", "<a href=\"x\">a</a><div><a href=\"x\">b</a><a href=\"y\">c</a></div><a href=\"y\">d</a>"),
        ("<table><b>a<tr><td>b</table>c", "<b>a</b><table><tbody><tr><td>b</td></tr></tbody></table><b>c</b>"),
        ("<b><i><u><s><em><p>a</b>b", "<b><i><u><s><em></em></s></u></i></b><u><s><em><p><b>a</b>b</p></em></s></u>"),
        ("<b>a<svg><g>b</g></svg>c", "<b>a<svg><g>b</g></svg>c</b>"),
        ("</p><i>a</body>b", "<i>ab</i>"),
        ("<b><p>a</b>b<p>c", "<b></b><p><b>a</b>b</p><p>c</p>"),
        ("<button><b>a</button>b", "<button><b>a</b></button><b>b</b>"),
    ])
    func formattingGoesOnUntilItsEndTag(html: String, expected: String) {
        let dom: DOMTree = HTMLParser(body: html).parse()
        #expect(dom.descendants(of: dom.root, tag: "body").first.map({ HTMLSerializer.inner(of: dom.ref($0)) }) == expected)
    }

    @Test func aPageWithManyOpenTagsIsReadQuickly() {
        let count: Int = 5_000
        let html: String = String(repeating: "<font color=red><p>a", count: count)
        let time: Duration = ContinuousClock().measure({ #expect(HTMLParser(body: html).parse().nodeCount > count) })
        #expect(time < .seconds(5))
    }
}
