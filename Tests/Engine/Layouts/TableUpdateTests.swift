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
        [[.text("a much longer text than before", in: "e")]], [[.empty("d")]], [[.text("a much longer text than before", in: "e")], [.text("x", in: "e")]],
        [[.remove("r1")]], [[.add("tr", ["id": "new"], into: "g"), .markup("<td>new<td>row", in: "new")]], [[.move("r3", into: "g", before: "r1")]], [[.add("td", ["id": "new"], into: "r1", before: "d"), .text("first", in: "new")]],
        [[.style("width", of: "t", to: "400px")]], [[.style("width", of: "t", to: "50%")]], [[.style("height", of: "t", to: "300px")]], [[.style("width", of: "d", to: "200px")]], [[.style("height", of: "d", to: "90px")]], [[.style("height", of: "r2", to: "90px")]], [[.style("width", of: "c", to: "150px")]],
        [[.style("border-spacing", of: "t", to: "9px")]], [[.style("border-collapse", of: "t", to: "collapse"), .style("border", of: "d", to: "2px solid")]], [[.style("padding", of: "d", to: "12px")]], [[.style("vertical-align", of: "e", to: "bottom"), .markup("a<br>b<br>c", in: "d")]],
        [[.style("display", of: "r2", to: "none")]], [[.style("display", of: "d", to: "none")]], [[.style("display", of: "t", to: "block")]], [[.style("display", of: "t", to: "none")]], [[.style("display", of: "after", to: "table-cell")]], [[.text("A longer caption for it", in: "cap")]], [[.remove("cap")]],
        [[.text("the inner table grows a lot now", in: "k")]], [[.style("width", of: "n", to: "300px")]], [[.style("float", of: "t", to: "right")]], [[.style("margin", of: "t", to: "0 auto")]], [[.style("table-layout", of: "t", to: "fixed"), .style("width", of: "t", to: "300px")]], [[.remove("h")]],
        [[.attribute("rowspan", of: "f", to: "1")]], [[.attribute("colspan", of: "d", to: "2")]], [[.style("font-size", of: "d", to: "30px")]], [[.style("direction", of: "t", to: "rtl")]], [[.markup("<div style=\"position: absolute\">off</div>on", in: "d")]], [[.style("width", of: "body", to: "120px")]], [[.style("order", of: "d", to: "2")]],
    ] as [[[PageEdit]]])
    func aChangeGivesTheSameAsANewLayout(steps: [[PageEdit]]) {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        page.frame.setStyleRules(defaultStyleSheet)
        page.frame.setNeedsRender()
        page.frame.render()
        page.apply(steps)
        expectAllLayoutFieldsClean(page.tree)
        expectIncrementalMatchesFull(page)
    }

    @Test func aCellThatChangesLeavesTheOthersAlone() throws {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: "")
        page.frame.setStyleRules(defaultStyleSheet)
        page.frame.setNeedsRender()
        page.frame.render()
        let before: Rect = page.tree.selfRect(try #require(page.firstElement(id: "a")?.ref.layoutID))
        page.apply([.text("z", in: "e")])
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
