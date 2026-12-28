import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FormattingChangeTests {
    private func page(_ html: String, _ css: String) -> BoxPage {
        return BoxPage(html, css)
    }

    // CSS 2.1 §9.4.1 and §9.5
    @Test(arguments: [
        ("<div id=x><div id=f></div></div><p>text after the float</p>", "x", "overflow", ["hidden", "visible", "hidden"]), ("<div id=f></div><div id=x><p>text</p></div>", "x", "overflow", ["hidden", "visible", "scroll"]), ("<div id=x><div id=f></div></div><p>text</p>", "x", "display", ["grid", "block", "flex", "block"]),
        ("<div id=f></div><div id=x><div id=k></div></div><div id=g>beside</div>", "f", "height", ["10px", "90px"]), ("<div id=f></div><p>one</p><div>two<b style=\"position: absolute\">x</b></div>", "f", "height", ["5px", "90px"]), ("<div id=x>text<b id=k style=\"height: 50px\">x</b></div><div id=l style=\"float: right; clear: both\">beside</div><div id=f></div>", "k", "float", ["right", "none", "left"]), ("<div id=f></div><p></p><div id=g>beside</div>", "f", "height", ["35px", "5px", "35px"]),
    ])
    func floatsStayInsideOrComeOut(html: String, id: String, property: String, values: [String]) throws {
        let page: BoxPage = page(html, "#f { float: left; width: 60px; height: 50px; } #g { display: grid; margin-top: 30px; } div#x { max-height: 20px; }")
        for value: String in values {
            try page.set(id, property, value)
            page.expectSettled()
        }
    }

    @Test(arguments: ["<img id=x width=60 height=40>", "<input id=x style=\"width: 60px\">", "<button id=x>Go on</button>", "<iframe id=x width=60 height=40></iframe>"])
    func zoomAndDirectionReachTheLine(html: String) throws {
        for outer: String in ["<p id=p>aaa \(html) bbb ccc</p>", "<p id=p><b>a</b></p><div id=d>\(html)</div>"] {
            for display: String in ["inline", "block"] {
                let page: BoxPage = page(outer, "#p, #d { width: 150px; } #x { display: \(display); }")
                for (id, property, value): (String, String, String) in [
                    ("x", "zoom", "2"), ("x", "zoom", "4"), ("x", "zoom", "1"), ("x", "direction", "rtl"), ("p", "direction", "rtl"), ("c", "direction", "rtl"), ("x", "position", "absolute"), ("x", "position", "static"), ("p", "direction", "ltr"), ("x", "direction", "ltr"),
                ] {
                    try page.set(id, property, value)
                    page.expectSettled()
                }
            }
        }
    }

    @Test func aLabelMovesWithItsButtonInRightToLeftText() throws {
        let page: BoxPage = page("<p id=p><button id=x>Go</button></p>", "#p { direction: rtl; } #x { direction: ltr; }")
        let button: LayoutID = try page.box("x")
        let line: LayoutID = try #require(page.page.tree.childrenIDs(of: button).first)
        #expect(page.page.tree.x(line) == page.page.tree.x(button))
        let place: [CGFloat] = try page.place()
        #expect(place[0] > 300)
    }

    @Test func aWideImageHasNoEmptyLineAboveIt() throws {
        let page: BoxPage = page("<div id=d><img id=x width=200 height=40></div>", "#d { width: 90px; }")
        let box: ElementRef = try #require(page.page.firstElement(id: "d"))
        let image: LayoutID = try page.box("x")
        let line: LayoutID = try #require(page.page.tree.parentID(of: image))
        let block: LayoutID = try #require(page.page.tree.parentID(of: line))
        #expect(page.page.tree.domID(of: block) == box.id)
        #expect(page.page.tree.childrenIDs(of: block) == [line])
    }

    @Test(arguments: [1, 2, 3, 4] as [UInt64])
    func manyRandomChanges(start: UInt64) throws {
        let pages: [(String, String, [String])] = [
            (
                "<div id=f>float me</div><div id=x>some text to break here<div id=y><div id=k></div>loose</div><img id=i width=60 height=40></div><div id=g><p id=h>one</p><p>two</p></div><p id=p>a <img id=j width=30 height=20> <input id=q> <button id=u>Go on</button> b</p>",
                "#f { float: left; } #i { display: block; } #g { display: grid; grid-template-columns: 1fr auto; } #q { width: 50px; }", ["c", "x", "y", "f", "g", "h", "i", "j", "q", "k", "u", "p"]
            ),
            (
                "<p id=a>one</p><p id=b>two two</p><div id=x><p id=h>three</p></div>loose<input id=q><img id=i width=30 height=20><button id=u>Go on</button><div id=e><p id=f>x</p><p id=y>y</p></div>",
                "#c { display: flex; gap: 4px; } #e { display: flex; } #b { flex: 1; } #q { width: 40px; }", ["c", "a", "b", "x", "h", "q", "i", "u", "e", "f", "y"]
            ),
        ]
        let changes: [(String, [String])] = [
            ("width", ["auto", "70px"]), ("height", ["auto", "10px", "70px"]), ("max-height", ["none", "30px"]), ("margin", ["0", "8px", "0 auto"]), ("padding", ["0", "6px"]), ("position", ["static", "relative", "absolute"]), ("inset", ["auto", "0"]), ("display", ["block", "block", "grid", "flex", "none", "inline"]),
            ("float", ["none", "left", "right"]), ("clear", ["none", "both"]), ("zoom", ["1", "2"]), ("overflow", ["visible", "hidden"]), ("direction", ["ltr", "rtl"]), ("font-size", ["10px", "20px"]), ("white-space", ["normal", "nowrap"]),
        ]
        for (html, css, ids): (String, String, [String]) in pages {
            let page: BoxPage = page(html, css)
            var seed: UInt64 = start
            func random(_ count: Int) -> Int {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int((seed >> 33) % UInt64(count))
            }
            for _ in 0..<80 {
                let change: (String, [String]) = changes[random(changes.count)]
                try page.set(ids[random(ids.count)], change.0, change.1[random(change.1.count)])
                page.expectSettled()
            }
        }
    }
}
