import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS Text 3 §6.1 and HTML §15.3.3
@Suite(.serialized)
@MainActor
struct TextAlignTests {
    // "aL bC" says that the text a is at the left of the page and b is in its center. A number is the middle in percent.
    // A page that starts with Q has no doctype.
    @Test(arguments: [
        ("<p style='text-align:left'>a", "aL"),
        ("<p style='text-align:right'>a", "aR"),
        ("<p style='text-align:center'>a", "aC"),
        ("<p style='text-align:end'>a", "aR"),
        ("<p style='text-align:justify'>a", "aL"),
        ("<p dir=rtl>a", "aR"),
        ("<p dir=rtl style='text-align:left'>a", "aL"),
        ("<p dir=rtl style='text-align:end'>a", "aL"),
        ("<p dir=rtl style='text-align:center'>a", "aC"),
        ("<div style='text-align:right'><div>a</div>b<p>c</p></div>", "aR bR cR"),
        ("<div style='text-align:center'>a<div style='text-align:left'>b</div>c</div>", "aC bL cC"),
        ("<div style='text-align:right'><span style='text-align:left'>a</span><p>b</p></div>", "aR bR"),
        ("<div style='text-align:right'><span style='text-align:left'>a</span></div>", "aR"),
        ("<center>a<p>b</p></center>", "aC bC"),
        ("<p align=right>a", "aR"),
        ("<div align=center>a<p>b</p></div>", "aC bC"),
        ("<h1 align=center>a</h1>", "aC"),
        ("<p align=middle>a", "aC"),
        ("<p align=nonsense>a", "aL"),
        ("<table width=400 cellspacing=0><tr><th width=200>a<td align=right>b</table>", "a25 bR"),
        ("<table width=400 cellspacing=0><tr align=right><th width=200>a<td>b</table>", "aC bR"),
        ("<table width=400 cellspacing=0 style='text-align:left'><tr><th>a</table>", "aL"),
        ("<table width=400 cellspacing=0><caption>a</caption><tr><td align=center>b</table>", "aC bC"),
        ("<center><table width=400 cellspacing=0><tr><td>a</table></center>", "aL"),
        ("Q<center><table width=400 cellspacing=0><tr><td>a</table></center>", "aL"),
        ("Q<div style='text-align:right'><table width=400><tr><th>a</table></div>", "aC"),
        ("<div style='float:left;width:100px;height:50px'></div><div style='text-align:center'>a</div>", "a63"),
        ("<div style='float:right;width:100px;height:50px'></div><div style='text-align:right'>a</div>", "a74"),
        ("<div style='text-align:right'><button style='width:400px;box-sizing:border-box;border:0;padding:0'>a</button></div>", "aC"),
        ("<button style='width:400px;box-sizing:border-box;border:0;padding:0;text-align:left'>a</button>", "aL"),
        ("<button style='width:400px;box-sizing:border-box;border:0;padding:0;text-align:right'>a</button>", "aR"),
        ("<table align=left width=400 cellspacing=0><tr align=center><td>a</table>", "aC"), ("<div align=right><table width=200 cellspacing=0><tr><td align=right>a</table></div>", "aR"),
    ])
    func linesAreAligned(html: String, expected: String) {
        #expect(places(page(html)) == expected)
    }

    @Test func textThatDoesNotFitStartsAtTheStart() {
        let word: String = String(repeating: "m", count: 100)
        for align: String in ["center", "right", "end"] {
            let page: LayoutTestPage = page("<p style='text-align:\(align)'>\(word)")
            #expect(page.textPoint(word, offset: 0).x == left(page))
        }
    }

    @Test func everyLineIsAlignedByItself() {
        let page: LayoutTestPage = page("<p style='text-align:right'>one<br>twenty")
        #expect(page.textPoint("one", offset: 3).x == page.textPoint("twenty", offset: 6).x)
        #expect(page.textPoint("one", offset: 0).x > page.textPoint("twenty", offset: 0).x)
    }

    @Test(arguments: [
        "$('p').style.textAlign = 'right'", "$('p').style.textAlign = 'center'; document.body.style.width = '300px'", "$('o').style.textAlign = 'center'", "$('o').setAttribute('align', 'right')", "$('t').style.textAlign = 'right'",
        "$('p').style.textAlign = 'right'; $('p').offsetWidth; $('p').style.textAlign = ''", "$('p').style.textAlign = 'right'; $('p').offsetWidth; $('i').textContent = 'much longer than before'", "$('b').style.textAlign = 'left'",
        "$('p').style.textAlign = 'center'; $('p').offsetWidth; $('p').style.fontSize = '30px'", "$('o').style.textAlign = 'end'; $('o').offsetWidth; $('o').style.direction = 'rtl'",
    ])
    func aChangeGivesTheSameAsANewLayout(code: String) {
        let page: LayoutTestPage = page("<div id=o>loose <div>in</div> text</div><p id=p>some <i id=i>text</i> here<br>more</p><table id=t width=300><tr><th>a<td>b</table><button id=b style='width:200px'>go</button>")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        js.run(script: "test", code: "function $(id) { return document.getElementById(id); } \(code)")
        page.frame.render()
        expectAllLayoutFieldsClean(page.tree)
        expectIncrementalMatchesFull(page)
    }

    @Test(arguments: [
        ("text-align: center", "center"), ("text-align: RIGHT", "right"), ("text-align: -webkit-center", "-webkit-center"), ("text-align: nonsense", "start"), ("", "start"),
    ])
    func scriptsReadTheValue(css: String, expected: String) {
        let page: LayoutTestPage = page("<p id=p style='\(css)'>a")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        page.frame.setJSRuntime(js)
        #expect(withExtendedLifetime(page, { js.evaluate("getComputedStyle(document.getElementById('p')).textAlign") }) == expected)
    }

    @Test(arguments: [("center", true), ("end", true), ("justify", false), ("nonsense", false)])
    func supportsTellsWhatWorks(value: String, expected: Bool) {
        #expect(SupportsCondition.evaluate("(text-align: \(value))") == expected)
    }

    // MARK: - Helpers

    private func page(_ html: String) -> LayoutTestPage {
        let isQuirky: Bool = html.hasPrefix("Q")
        let page: LayoutTestPage = LayoutTestPage(html: (isQuirky ? "" : "<!DOCTYPE html>") + "<html><body>\(isQuirky ? String(html.dropFirst()) : html)</body></html>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser("html, body { margin: 0; padding: 0; } body { width: 400px; }").parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()
        return page
    }

    private func left(_ page: LayoutTestPage) -> CGFloat {
        return page.firstElement(tag: "body")?.ref.layoutID.map({ page.tree.x($0) }) ?? 0
    }

    private func places(_ page: LayoutTestPage) -> String {
        return ["a", "b", "c"].filter({ (word: String) -> Bool in
            treeToList(page.frame.nodes).contains(where: { $0.text?.text.trimmingCharacters(in: .whitespaces) == word })
        }).map({ (word: String) -> String in
            let start: CGFloat = page.textPoint(word, offset: 0).x - left(page)
            let end: CGFloat = page.textPoint(word, offset: 1).x - left(page)
            if start < 8 { return word + "L" }
            if 400 - end < 8 { return word + "R" }
            return abs(start - (400 - end)) < 8 ? word + "C" : word + String(Int(((start + end) / 8).rounded()))
        }).joined(separator: " ")
    }
}
