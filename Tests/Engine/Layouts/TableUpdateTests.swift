import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TableUpdateTests {
    private static let html: String = """
        <!DOCTYPE html><html><body><table id="t"><col id="c"><col><caption id="cap">Name</caption><thead id="h"><tr id="r0"><th id="a">one<th id="b">two</thead><tbody id="g"><tr id="r1"><td id="d">some words here<td id="e">x\
        <tr id="r2"><td id="f" rowspan="2">tall<td id="i">y<tr id="r3"><td id="j"><table id="n"><tr><td id="k">inner</table></table><p id="after">after</p></body></html>
        """

    @Test(arguments: [
        "$('e').textContent = 'a much longer text than before'", "$('d').textContent = ''", "$('e').textContent = 'a much longer text than before'; $('d').offsetWidth; $('e').textContent = 'x'",
        "$('r1').remove()", "$('g').appendChild(document.createElement('tr')).innerHTML = '<td>new<td>row'", "$('g').insertBefore($('r3'), $('r1'))", "$('r1').insertBefore(document.createElement('td'), $('d')).textContent = 'first'",
        "$('t').style.width = '400px'", "$('t').style.width = '50%'", "$('t').style.height = '300px'", "$('d').style.width = '200px'", "$('d').style.height = '90px'", "$('r2').style.height = '90px'", "$('c').style.width = '150px'",
        "$('t').style.borderSpacing = '9px'", "$('t').style.borderCollapse = 'collapse'; $('d').style.border = '2px solid'", "$('d').style.padding = '12px'", "$('e').style.verticalAlign = 'bottom'; $('d').innerHTML = 'a<br>b<br>c'",
        "$('r2').style.display = 'none'", "$('d').style.display = 'none'", "$('t').style.display = 'block'", "$('t').style.display = 'none'", "$('after').style.display = 'table-cell'", "$('cap').textContent = 'A longer caption for it'", "$('cap').remove()",
        "$('k').textContent = 'the inner table grows a lot now'", "$('n').style.width = '300px'", "$('t').style.float = 'right'", "$('t').style.margin = '0 auto'", "$('t').style.tableLayout = 'fixed'; $('t').style.width = '300px'", "$('h').remove()",
        "$('f').setAttribute('rowspan', '1')", "$('d').setAttribute('colspan', '2')", "$('d').style.fontSize = '30px'", "$('t').style.direction = 'rtl'", "$('d').innerHTML = '<div style=\"position: absolute\">off</div>on'", "document.body.style.width = '120px'", "$('d').style.order = '2'",
    ])
    func aChangeGivesTheSameAsANewLayout(code: String) {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        page.frame.setStyleRules(defaultStyleSheet)
        page.frame.setNeedsRender()
        page.frame.render()
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        js.run(script: "test", code: "function $(id) { return document.getElementById(id); } \(code)")
        page.frame.render()
        expectAllLayoutFieldsClean(page.tree)
        expectIncrementalMatchesFull(page)
    }

    @Test func aCellThatChangesLeavesTheOthersAlone() throws {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        page.frame.setStyleRules(defaultStyleSheet)
        page.frame.setNeedsRender()
        page.frame.render()
        let before: Rect = page.tree.selfRect(try #require(page.firstElement(id: "a")?.ref.layoutID))
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        js.run(script: "test", code: "document.getElementById('e').textContent = 'z'")
        page.frame.render()
        #expect(page.tree.selfRect(try #require(page.firstElement(id: "a")?.ref.layoutID)) == before)
    }

    // CSS 2.1 §17.2.1: inline contents that stand side by side share one cell.
    @Test(arguments: [["a", "b"], ["b", "a"], ["b", "c", "a"], ["a", "b", "c"]], ["inline", "inline-block"])
    func cellsThatBecomeInlineShareACell(order: [String], display: String) throws {
        let page: BoxPage = BoxPage(
            "<div id=t><div id=a class=c>aa</div><div id=b class=c>bbbb</div><div id=c class=c>cc</div></div>",
            "#t { display: table; } .c { display: table-cell; }"
        )
        for step: String in order + order {
            let next: String = page.page.firstElement(id: step)!.ref.style.computed.layout.display.isBlockLevel ? display : "table-cell"
            try page.set(step, "display", next)
            page.expectSettled()
        }
    }

    // CSS Box Alignment 3 §6.1 and CSS 2.1 §17.5.3: stretching a table does not change the height that its contents need.
    @Test(arguments: ["display: grid; grid-template-columns: 90px 90px", "display: flex", "display: grid", "display: grid; height: 200px"])
    func aStretchedTableShrinksWithItsNeighbour(css: String) throws {
        let page: BoxPage = BoxPage(
            "<div id=g><div id=a>a<p id=h></p></div><div id=b><div class=r><div class=d>b</div></div><div id=k class=cap></div></div></div>",
            "#g { \(css); } #b { display: table; } .r { display: table-row; } .d { display: table-cell; } .cap { display: table-caption; }"
        )
        for (id, property, value): (String, String, String) in [
            ("h", "height", "90px"), ("h", "height", "5px"), ("k", "height", "30px"), ("b", "height", "60px"), ("b", "height", "auto"), ("k", "height", "0px"),
            ("b", "display", "block"), ("b", "display", "table"), ("a", "display", "table"), ("h", "height", "50px"), ("h", "height", "0px"), ("a", "display", "block"),
        ] {
            try page.set(id, property, value)
            page.expectSettled()
        }
    }
}
