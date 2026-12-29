import Testing

@testable import Engine

// HTML §13.2.6.4.9 to §13.2.6.4.15
@Suite
@MainActor
struct TableParsingTests {
    @Test(arguments: [
        ("<table><tr><td>a</table>b", "<table><tbody><tr><td>a</td></tr></tbody></table>b"),
        ("<table><td>a<td>b<tr><td>c</table>", "<table><tbody><tr><td>a</td><td>b</td></tr><tr><td>c</td></tr></tbody></table>"),
        ("<table><tr><td>a<tbody><tr><td>b</table>", "<table><tbody><tr><td>a</td></tr></tbody><tbody><tr><td>b</td></tr></tbody></table>"),
        ("<table><thead><td>a<tr><td>b</table>", "<table><thead><tr><td>a</td></tr><tr><td>b</td></tr></thead></table>"),
        ("<table><col><col><tr><td>a</table>", "<table><colgroup><col><col></colgroup><tbody><tr><td>a</td></tr></tbody></table>"),
        ("<table><col></tr><col></table>", "<table><colgroup><col></colgroup><colgroup><col></colgroup></table>"),
        ("<table><caption>a<tr><td>b</table>", "<table><caption>a</caption><tbody><tr><td>b</td></tr></tbody></table>"),
        ("<table><tbody><td>a</table>", "<table><tbody><tr><td>a</td></tr></tbody></table>"),
        ("<div><tr><td>a</td></tr>b</div>", "<div>ab</div>"),
        ("<td>a", "a"),
        ("<table><tr><td>a<table><tr><td>b</table>c</table>d", "<table><tbody><tr><td>a<table><tbody><tr><td>b</td></tr></tbody></table>c</td></tr></tbody></table>d"),
        ("<table><tr><td>a</td></tr><table><tr><td>b</table>", "<table><tbody><tr><td>a</td></tr></tbody></table><table><tbody><tr><td>b</td></tr></tbody></table>"),
        ("<table><form id=f><tr><td><input></form></table>a", "<table><form id=\"f\"></form><tbody><tr><td><input></td></tr></tbody></table>a"),
        ("<table><tr><form><td><input><tr><td><button>b</button></table><input>", "<table><tbody><tr><form></form><td><input></td></tr><tr><td><button>b</button></td></tr></tbody></table><input>"),
        ("<table><colgroup><col></colgroup><col><tr></table>", "<table><colgroup><col></colgroup><colgroup><col></colgroup><tbody><tr></tr></tbody></table>"),
        ("<table><tr><td>a</caption></colgroup></tbody><td>b</table>", "<table><tbody><tr><td>a</td></tr></tbody><tbody><tr><td>b</td></tr></tbody></table>"),
        ("<table></table>", "<table></table>"),
        ("<table><tfoot><tr><td>a<thead><tr><td>b</table>", "<table><tfoot><tr><td>a</td></tr></tfoot><thead><tr><td>b</td></tr></thead></table>"),
        ("<table><tr><th>a</th></td><td>b</tr></tr><tr></table>", "<table><tbody><tr><th>a</th><td>b</td></tr><tr></tr></tbody></table>"),
    ])
    func whatTheTableLeavesOutIsAdded(html: String, expected: String) {
        #expect(body(of: HTMLParser(body: html)) == expected)
    }

    // HTML §13.2.6.1 "foster parenting"
    @Test(arguments: [
        ("<table>a<tr><td>b</table>c", "a<table><tbody><tr><td>b</td></tr></tbody></table>c"),
        ("<div>x<table><tr>a<td>b</td>c</tr>d</table>e</div>", "<div>xacd<table><tbody><tr><td>b</td></tr></tbody></table>e</div>"),
        ("<table><div>a<p>b</div><tr><td>c</table>", "<div>a<p>b</p></div><table><tbody><tr><td>c</td></tr></tbody></table>"),
        ("<table> <tr> <td>a</td> </tr> </table>", "<table> <tbody><tr> <td>a</td> </tr> </tbody></table>"),
        ("<table><!--a--><tr><!--b--></table>", "<table><!--a--><tbody><tr><!--b--></tr></tbody></table>"),
        ("<table><input type=hidden name=a><input name=b><tr><input type=HIDDEN name=c></table>", "<input name=\"b\"><table><input type=\"hidden\" name=\"a\"><tbody><tr><input type=\"HIDDEN\" name=\"c\"></tr></tbody></table>"),
        ("<table><script>a</script><style>b</style><tr><script>c</script></table>", "<table><script>a</script><style>b</style><tbody><tr><script>c</script></tr></tbody></table>"),
        ("<table><tr><td>a<table>b<tr><td>c</table>d</table>", "<table><tbody><tr><td>ab<table><tbody><tr><td>c</td></tr></tbody></table>d</td></tr></tbody></table>"),
        ("<table><br><img><tr></table>", "<br><img><table><tbody><tr></tr></tbody></table>"),
        ("<table><a href=x>a</a><tr><td>b</table>", "<a href=\"x\">a</a><table><tbody><tr><td>b</td></tr></tbody></table>"),
        ("<table><p>a<tr><td>b</td><p>c</table>d", "<p>a</p><p>c</p><table><tbody><tr><td>b</td></tr></tbody></table>d"),
        ("<table><caption>a</caption>b</table>", "b<table><caption>a</caption></table>"),
        ("<table><select><option>a</select><tr><td>b</table>", "<select><option>a</option></select><table><tbody><tr><td>b</td></tr></tbody></table>"),
        ("<table><tr></p><td>a</table>", "<p></p><table><tbody><tr><td>a</td></tr></tbody></table>"),
        ("<table><col>a<tr></table>", "a<table><colgroup><col></colgroup><tbody><tr></tr></tbody></table>"),
        ("<table><p>a<form></form></table>", "<p>a<form></form></p><table></table>"),
        ("<p>a<table>b</table>c", "<p>ab<table></table>c</p>"),
        ("<body><template><tr>a<td>b</td></tr></template>", "<template><tr><td>b</td></tr>a</template>"),
    ])
    func whatIsInNoCellGoesInFrontOfTheTable(html: String, expected: String) {
        #expect(body(of: HTMLParser(body: html)) == expected)
    }

    // HTML §13.4
    @Test(arguments: [
        ("table", "<tr><td>a", "<tbody><tr><td>a</td></tr></tbody>"),
        ("tbody", "<tr><td>a<tr><td>b", "<tr><td>a</td></tr><tr><td>b</td></tr>"),
        ("tr", "<td>a<td>b", "<td>a</td><td>b</td>"),
        ("tr", "<tr><td>a</tr>", "<td>a</td>"),
        ("tbody", "<td>a</tbody></table>", "<tr><td>a</td></tr>"),
        ("div", "<tr><td>a", "a"),
        ("td", "<td>a</td>b", "ab"),
        ("table", "<td>a</table>b", "<tbody><tr><td>ab</td></tr></tbody>"),
        ("colgroup", "<col><col>", "<col><col>"),
        ("table", "<col>", "<colgroup><col></colgroup>"),
        ("tr", "<td>a</tr><td>b", "<td>a</td><td>b</td>"),
        ("div", "<table><tr><td>a</table>", "<table><tbody><tr><td>a</td></tr></tbody></table>"),
        ("caption", "a<tr>b", "ab"),
        ("ul", "<li>a<li>b", "<li>a</li><li>b</li>"),
        ("select", "<option>a<option>b", "<option>a</option><option>b</option>"),
        ("table", "<thead><tr><th>a<tbody><tr><td>b", "<thead><tr><th>a</th></tr></thead><tbody><tr><td>b</td></tr></tbody>"),
        ("table", "a<tr><td>b", "a<tbody><tr><td>b</td></tr></tbody>"),
        ("tbody", "<tr><td>a</td></tr>b", "<tr><td>a</td></tr>b"),
        ("tr", "<td>a</td>b", "<td>a</td>b"),
        ("tbody", "<tr><td>a</td>b", "<tr><td>a</td></tr>b"), ("tbody", "<li>a<tfoot>b", "<li>ab</li>"), ("caption", "<p>a<td>b", "<p>ab</p>"),
        ("tbody", "<tr><td>a<col><td>b", "<tr><td>a</td></tr><tr><td>b</td></tr>"),
        ("template", "<tr><td>a", "<tr><td>a</td></tr>"), ("template", "<td>a<td>b", "<td>a</td><td>b</td>"),
    ])
    func aFragmentFitsItsElement(context: String, markup: String, expected: String) {
        #expect(body(of: HTMLParser(fragment: markup, context: context, isScripting: true)) == expected)
    }

    // MARK: - Helpers

    private func body(of parser: HTMLParser) -> String {
        let dom: DOMTree = parser.parse()
        return dom.descendants(of: dom.root, tag: "body").first.map({ HTMLSerializer.inner(of: dom.ref($0)) }) ?? ""
    }
}
