import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS 2.1 §17 and HTML §15.3.8. "[30,20]" stands for a box of 30 by 20 pixels.
@Suite(.serialized)
@MainActor
struct TableLayoutTests {
    @Test(arguments: [
        ("<table><tr><td>[30,20]<td>[50,10]<tr><td>[10,10]<td>[20,30]</table>", "table 0 0 90 60|td 2 2 32 22|div 3 3 30 20|td 36 2 52 22|div 37 8 50 10|td 2 26 32 32|div 3 37 10 10|td 36 26 52 32|div 37 27 20 30"),
        ("<table width=300><tr><td>[30,20]<td>[60,10]</table>", "table 0 0 300 26|td 2 2 100.1 22|div 3 3 30 20|td 104.1 2 193.9 22|div 105.1 8 60 10"),
        ("<table width='80%' cellspacing=0 cellpadding=0><tr><td width=100>[30,20]<td>[60,10]</table>", "table 0 0 400 20|td 0 0 100 20|div 0 0 30 20|td 100 0 300 20|div 100 5 60 10"),
        ("<table width=300><tr><td width=50>[20,10]<td width=100>[20,10]</table>", "table 0 0 300 16|td 2 2 99.3 12|div 3 3 20 10|td 103.3 2 194.7 12|div 104.3 3 20 10"),
        ("<table width=400><tr><td width='25%'>[20,10]<td>[40,10]<td>[40,10]</table>", "table 0 0 400 16|td 2 2 98 12|div 3 3 20 10|td 102 2 147 12|div 103 3 40 10|td 251 2 147 12|div 252 3 40 10"),
        ("<table><tr><td width='50%'>[20,10]<td>[40,10]</table>", "table 0 0 90 16|td 2 2 42 12|div 3 3 20 10|td 46 2 42 12|div 47 3 40 10"),
        ("<table width='100%'><tr><td>[20,10]<td style='width:100%'>[20,10]</table>", "table 0 0 500 16|td 2 2 22 12|div 3 3 20 10|td 26 2 472 12|div 27 3 20 10"),
        ("<table width=300><tr><td width='10%'>[100,10]<td width='90%'>[20,10]</table>", "table 0 0 300 16|td 2 2 102 12|div 3 3 100 10|td 106 2 192 12|div 107 3 20 10"),
        ("<table style='width:20px'><tr><td>[100,10]</table>", "table 0 0 106 16|td 2 2 102 12|div 3 3 100 10"),
        ("<table><col width=70><col><tr><td>[10,10]<td>[50,10]</table>", "table 0 0 128 16|td 2 2 70 12|div 3 3 10 10|td 74 2 52 12|div 75 3 50 10"),
        ("<table style='table-layout:fixed;width:300px'><tr><td width=50>[100,10]<td>[20,10]<td>[20,10]</table>", "table 0 0 300 16|td 2 2 52 12|div 3 3 100 10|td 56 2 120 12|div 57 3 20 10|td 178 2 120 12|div 179 3 20 10"),
        ("<table style='table-layout:fixed;width:50px'><tr><td width=120>[5,10]</table>", "table 0 0 126 16|td 2 2 122 12|div 3 3 5 10"),
        ("<table style='min-width:200px'><tr><td>[20,10]</table>", "table 0 0 200 16|td 2 2 196 12|div 3 3 20 10"),
        ("<table style='max-width:30px'><tr><td>[100,10]</table>", "table 0 0 106 16|td 2 2 102 12|div 3 3 100 10"),
    ])
    func columnsShareTheWidth(html: String, expected: String) {
        #expect(rects(html) == expected)
    }

    @Test(arguments: [
        ("<table><tr><td colspan=2>[100,20]<tr><td>[20,10]<td>[40,10]</table>", "table 0 0 106 40|td 2 2 102 22|div 3 3 100 20|td 2 26 34.4 12|div 3 27 20 10|td 38.4 26 65.6 12|div 39.4 27 40 10"),
        ("<table cellspacing=0><tr><td width=50>[20,40]<td>[10,40]<tr><td colspan=2>[110,10]</table>", "table 0 0 112 54|td 0 0 52 42|div 1 1 20 40|td 52 0 60 42|div 53 1 10 40|td 0 42 112 12|div 1 43 110 10"),
        ("<table><tr><td rowspan=2>[20,80]<td>[40,10]<tr><td>[40,10]</table>", "table 0 0 70 86|td 2 2 22 82|div 3 3 20 80|td 26 2 42 12|div 27 3 40 10|td 26 16 42 68|div 27 45 40 10"),
        ("<table><tr><td rowspan=0>[20,10]<td>[20,10]<tr><td>[20,10]<tr><td>[20,10]</table>", "table 0 0 50 44|td 2 2 22 40|div 3 17 20 10|td 26 2 22 12|div 27 3 20 10|td 26 16 22 12|div 27 17 20 10|td 26 30 22 12|div 27 31 20 10"),
        ("<table width='100%'><col width=40><col><tr><td>[110,40]</table>", "table 0 0 500 46|td 2 2 496 42|div 3 3 110 40"),
    ])
    func cellsAcrossColumnsAndRows(html: String, expected: String) {
        #expect(rects(html) == expected)
    }

    @Test(arguments: [
        ("<table height=200><tr><td>[20,10]<tr><td>[20,30]</table>", "table 0 0 26 200|td 2 2 22 87|div 3 40.5 20 10|td 2 91 22 107|div 3 129.5 20 30"),
        ("<table height=200><tr height=20><td>[20,10]<tr><td>[20,30]</table>", "table 0 0 26 200|td 2 2 22 20|div 3 7 20 10|td 2 24 22 174|div 3 96 20 30"),
        ("<table><tr height=50><td valign=top>[20,10]<td>[20,10]<td valign=bottom>[20,10]</table>", "table 0 0 74 54|td 2 2 22 50|div 3 3 20 10|td 26 2 22 50|div 27 22 20 10|td 50 2 22 50|div 51 41 20 10"),
        ("<table><tr><td height=40>[20,10]<td>[20,10]</table>", "table 0 0 50 46|td 2 2 22 42|div 3 18 20 10|td 26 2 22 42|div 27 18 20 10"),
        ("<table height=100><thead><tr><td>[20,10]<tbody><tr><td>[20,10]</table>", "table 0 0 26 100|td 2 2 22 12|div 3 3 20 10|td 2 16 22 82|div 3 52 20 10"),
        ("<table><tfoot><tr><td>[20,10]<tbody><tr><td>[20,20]<thead><tr><td>[20,30]</table>", "table 0 0 26 74|td 2 60 22 12|div 3 61 20 10|td 2 36 22 22|div 3 37 20 20|td 2 2 22 32|div 3 3 20 30"),
    ])
    func rowsShareTheHeight(html: String, expected: String) {
        #expect(rects(html) == expected)
    }

    @Test(arguments: [
        ("<table align=center><tr><td>[20,10]</table>", "table 237 0 26 16|td 239 2 22 12|div 240 3 20 10"),
        ("<center><table><tr><td>[20,10]</table></center>", "table 237 0 26 16|td 239 2 22 12|div 240 3 20 10"),
        ("<div align=center><table><tr><td>[20,10]</table></div>", "div 0 0 500 16|table 237 0 26 16|td 239 2 22 12|div 240 3 20 10"),
        ("<table style='margin:10px auto'><tr><td>[20,10]</table>", "table 237 10 26 16|td 239 12 22 12|div 240 13 20 10"),
        ("<table align=right><tr><td>[20,10]</table>[30,30]", "table 474 0 26 16|td 476 2 22 12|div 477 3 20 10|div 0 0 30 30"),
        ("<div style='display:flex'><table><tr><td>[20,10]</table><div>[30,30]</div></div>", "div 0 0 500 30|table 0 0 26 30|td 2 2 22 26|div 3 10 20 10|div 26 0 30 30|div 26 0 30 30"),
        ("<div style='position:relative;height:50px'><table style='position:absolute;right:0;top:5px'><tr><td>[20,10]</table></div>", "div 0 0 500 50|table 474 5 26 16|td 476 7 22 12|div 477 8 20 10"),
    ])
    func aTableStandsInThePageLikeABlock(html: String, expected: String) {
        #expect(rects(html) == expected)
    }

    @Test(arguments: [
        ("<table cellspacing=0 cellpadding=5 border=1><tr><td>[30,20]<td>[60,10]</table>", "table 0 0 116 34|td 1 1 42 32|div 7 7 30 20|td 43 1 72 32|div 49 12 60 10"),
        ("<table width=300 border=2 cellspacing=4><tr><td>[20,10]<td>[20,10]</table>", "table 0 0 300 26|td 6 6 142 14|div 8 8 20 10|td 152 6 142 14|div 154 8 20 10"),
        ("<table style='border-spacing:10px 5px;padding:3px;border:2px solid'><tr><td>[10,10]<td>[50,10]<tr><td>[10,10]</table>", "table 0 0 104 49|td 15 10 12 12|div 16 11 10 10|td 37 10 52 12|div 38 11 50 10|td 15 27 12 12|div 16 28 10 10"),
        ("<table><tr><td style='padding:5px 10px;border:3px solid'>[20,10]<td>[20,10]</table>", "table 0 0 74 30|td 2 2 46 26|div 15 10 20 10|td 50 2 22 26|div 51 10 20 10"),
    ])
    func bordersAndSpacesCount(html: String, expected: String) {
        #expect(rects(html) == expected)
    }

    @Test(arguments: [
        ("<div style='display:table;width:200px;height:100px'><div style='display:table-cell;vertical-align:middle'>[20,40]</div></div>", "div 0 0 200 100|div 0 0 200 100|div 0 30 20 40"),
        ("<div style='display:table;width:200px'><div style='display:table-cell'>[20,10]</div><div style='display:table-cell;vertical-align:middle'>[20,40]</div></div>", "div 0 0 200 40|div 0 0 100 40|div 0 0 20 10|div 100 0 100 40|div 100 0 20 40"),
    ])
    func otherElementsCanBeTables(html: String, expected: String) {
        #expect(rects(html) == expected)
    }

    @Test(arguments: [
        ("<table><tr><td><table width='100%'><tr><td>[20,10]</table><tr><td>[200,10]</table>", "table 0 0 206 36|td 2 2 202 18|table 3 3 200 16|td 5 5 196 12|div 6 6 20 10|td 2 22 202 12|div 3 23 200 10"),
        ("<table></table>[10,10]", "table 0 0 0 0|div 0 0 10 10"),
        ("<table><tr><td>[20,10]<td></table>", "table 0 0 30 16|td 2 2 22 12|div 3 3 20 10|td 26 2 2 12"),
        ("<table dir=rtl cellspacing=0><tr><td>[10,10]<td>[50,10]</table>", "table 0 0 64 12|td 52 0 12 12|td 0 0 52 12"),
    ])
    func tablesInTablesAndEmptyOnes(html: String, expected: String) {
        #expect(rects(html) == expected)
    }

    // CSS 2.1 §17.6.2
    @Test(arguments: [
        ("<table style='border-collapse:collapse'><tr><td class=line>[20,10]<td class=line>[20,10]<tr><td class=line>[20,10]<td class=line>[20,10]</table>", "table 0 0 47 27|td 0 0 24 14|div 2 2 20 10|td 23 0 24 14|div 25 2 20 10|td 0 13 24 14|div 2 15 20 10|td 23 13 24 14|div 25 15 20 10"),
        ("<table class=line style='border-collapse:collapse'><tr><td class=line>[20,10]<td class=line>[20,10]</table>", "table 0 0 47 14|td 0 0 24 14|div 2 2 20 10|td 23 0 24 14|div 25 2 20 10"),
        ("<table style='border-collapse:collapse'><tr style='border-bottom:4px solid'><td>[20,10]<tr><td>[20,10]</table>", "table 0 0 22 28|td 0 0 22 12|div 1 1 20 10|td 0 16 22 12|div 1 17 20 10"),
    ])
    func sharedBordersAreOneLine(html: String, expected: String) {
        #expect(rects(html) == expected)
    }

    @Test func theCaptionIsAboveTheRows() {
        #expect(rects("<table><caption>[20,15]</caption><tr><td>[40,10]</table>") == "table 0 0 46 31|div 0 0 20 15|td 2 17 42 12|div 3 18 40 10")
    }

    // CSS 2.1 §9.5
    @Test(arguments: [
        ("<div style='float:right;width:300px;height:50px'></div><table cellspacing=0 cellpadding=0><tr><td>[80,10] <td>[70,10]</table>", "td 0 0 80 10|td 80 0 70 10"),
        ("<div style='float:right;width:300px;height:50px'></div><table cellspacing=0 cellpadding=0><tr><td><span>aaa bbb ccc ddd eee fff ggg hhh iii jjj kkk lll mmm nnn ooo ppp qqq rrr sss</span></table>", "td 0 0 200"),
        ("<div style='float:right;width:300px;height:50px'></div><table cellspacing=0 cellpadding=0><tr><td>[250,10]</table>", "td 0 50 250 10"),
    ])
    func aTableFitsBesideAFloat(html: String, expected: String) {
        #expect(rects(html, tags: ["td"]).hasPrefix(expected))
    }

    @Test func aRowHasABoxAroundItsCells() {
        #expect(rects("<table id=t><tr><td>[20,10]<td>[20,30]</table>", tags: ["tbody", "tr"]) == "tbody 2 2 46 32|tr 2 2 46 32")
    }

    // CSS Text 3 §5.1: a line can break at a space outside of the text that does not wrap.
    @Test(arguments: [
        ("<b>aaa</b> <b>bbb</b> <b>ccc</b>", "<b>aaa</b><br><b>bbb</b><br><b>ccc</b>"), ("<b>aaa, </b><b>bbb</b>", "<b>aaa, bbb</b>"),
        ("one <b>aaa bbb</b> two", "<b>aaa bbb</b>"), ("<b>aaa bbb</b>", "<b>aaa bbb</b>"),
        ("<b>aaa</b><b>bbb</b>", "<b>aaabbb</b>"),
    ])
    func aNarrowColumnFitsTheLongestPiece(html: String, same: String) {
        let widths: [String] = [html, same].map({ (content: String) -> String in
            return rects("<table width=1><tr><td>\(content.replacingOccurrences(of: "<b>", with: "<b style='white-space:nowrap;font-weight:normal'>"))</table>", tags: ["td"]).split(separator: " ")[3].description
        })
        #expect(widths[0] == widths[1])
    }

    @Test func aTableIsLaidOutQuickly() {
        let row: String = "<tr>" + String(repeating: "<td>word", count: 10)
        let time: Duration = ContinuousClock().measure({ _ = page("<table>" + String(repeating: row, count: 200) + "</table>") })
        #expect(time < .seconds(20))
    }

    // MARK: - Helpers

    private func page(_ html: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<!DOCTYPE html><html><body>\(html)</body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser("html, body { margin: 0; padding: 0; } body { width: 500px; } .line { border: 1px solid black; }").parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        return page
    }

    private func rects(_ html: String, tags: Set<String> = ["table", "td", "div"]) -> String {
        let boxes: String = html.replacingOccurrences(of: "\\[(\\d+),(\\d+)\\]", with: "<div style='width:$1px;height:$2px'></div>", options: .regularExpression)
        let page: LayoutTestPage = page(boxes)
        let tree: LayoutTree = page.tree
        let origin: Rect = page.firstElement(tag: "body")?.ref.layoutID.map({ tree.selfRect($0) }) ?? Rect(left: 0, top: 0, right: 0, bottom: 0)
        let isRightToLeft: Bool = html.contains("dir=rtl")
        let elements: [ElementRef] = treeToList(page.frame.nodes).compactMap({ $0.element })
        return elements.filter({ tags.contains($0.tag) && !(isRightToLeft && $0.tag == "div") }).compactMap({ (element: ElementRef) -> String? in
            guard let rect: Rect = element.ref.layoutID.map({ tree.selfRect($0) }) else { return nil }
            let values: [CGFloat] = [rect.left - origin.left, rect.top - origin.top, rect.right - rect.left, rect.bottom - rect.top]
            return element.tag + values.map({ " " + number($0) }).joined()
        }).joined(separator: "|")
    }

    private func number(_ value: CGFloat) -> String {
        let text: String = String(format: "%.1f", Double(value))
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}
