import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct InlineSpaceTests {
    // One letter is 9.6 px wide, so 300 px hold 31 letters.
    private static let rules: String = """
        body, div, p { display: block; }
        #x { width: 300px; font-family: monospace; font-size: 16px; }
        img { height: 10px; }
        i { padding: 0 5px; }
        u { white-space: nowrap; }
        s { font-size: 32px; }
        """

    private func page(_ html: String, css: String = "") -> BoxPage {
        return BoxPage("<div id=x>\(html)</div>", Self.rules + css)
    }

    // Each line as the text and the start of its pieces, "|" between lines.
    private func shown(_ page: BoxPage) throws -> String {
        let element: ElementRef = try #require(page.page.firstElement(id: "x"))
        let tree: LayoutTree = page.page.tree
        let left: CGFloat = tree.x(try page.box("x"))
        return page.page.lineIDs(in: element).map({ (line: LayoutID) -> String in
            let pieces: [(name: String, x: CGFloat)]
            if let boxes: [InlineBox] = tree.currentInlineBoxes(line) {
                pieces = boxes.map({ (name: tree.inlineText($0), x: $0.geometry.x) })
            } else {
                pieces = tree.childrenIDs(of: line).map({ (id: LayoutID) -> (name: String, x: CGFloat) in
                    tree.isText(id) ? (name: tree.textString(id), x: tree.x(id)) : (name: "#", x: tree.selfRect(id).left)
                })
            }
            return pieces.map({ "\($0.name)@\(Int(($0.x - left).rounded()))" }).joined(separator: " ")
        }).joined(separator: " | ")
    }

    @Test(arguments: [
        ("foo<b>bar</b>", "foo@0 bar@29"),
        ("link<b>bold</b>, comma", "link@0 bold@38 , comma@77"),
        ("(<i>x</i>)", "(@0 x@15 )@29"),
        ("a <b> c</b>", "a@0 c@19"),
        ("<b>a </b>c", "a@0 c@19"),
        ("<b>a </b> c", "a@0 c@19"),
        ("a<b> </b>c", "a@0 c@19"),
        (" <b> a</b>", "a@0"),
        ("a<br> b", "a@0 | b@0"),
        ("a<s> </s>b", "a@0 b@29"),
        ("<img width=20>a", "#@0 a@20"),
        ("<img width=20> a", "#@0 a@30"),
        ("a <img width=20> <img width=20><img width=20>b", "a@0 #@19 #@49 #@69 b@89"),
    ])
    func aSpaceIsOnlyWhereThePageHasOne(html: String, expected: String) throws {
        let page: BoxPage = page(html)
        page.expectSettled()
        #expect(try shown(page) == expected)
    }

    @Test(arguments: [
        ("aaaaaaaaaaaaaaaaaaaa bbbbbbb<b>cccccc</b> d", "aaaaaaaaaaaaaaaaaaaa@0 | bbbbbbb@0 cccccc@67 d@134"),
        ("aaaaaaaaaaaaaaaaaaaa bbbbbbb<wbr>cccccc", "aaaaaaaaaaaaaaaaaaaa bbbbbbb@0 | cccccc@0"),
        ("aaaaaaaaaaaaaaaaaaaa bbbbbbb<img width=60>c", "aaaaaaaaaaaaaaaaaaaa bbbbbbb@0 | #@0 c@60"),
        ("<u>aaaaaaaaaaaaaaaa</u> <u>bbbbbbbbb bbbbbbbbb</u>", "aaaaaaaaaaaaaaaa@0 | bbbbbbbbb bbbbbbbbb@0"),
        ("<u>aaaaaaaaaaaaaaaa </u> bbbbbbbbbbbbbbbbbb", "aaaaaaaaaaaaaaaa@0 | bbbbbbbbbbbbbbbbbb@0"),
        ("aaaaaaaaaaaaaaaaaaaa <u><img width=60> bbbbbbb</u>", "aaaaaaaaaaaaaaaaaaaa@0 | #@0 bbbbbbb@70"),
    ])
    func aLineBreaksOnlyWhereItMay(html: String, expected: String) throws {
        let page: BoxPage = page(html)
        page.expectSettled()
        #expect(try shown(page) == expected)
    }

    @Test(arguments: [
        ("foo<b>bar</b>", 6), ("a <b> c</b> ", 3), ("a<br> bb", 2), ("<b>aa</b>, b", 5),
    ])
    func aFloatIsAsWideAsItsPieces(html: String, letters: Int) throws {
        let page: BoxPage = page("<p id=f>\(html)</p>", css: "#f { float: left; }")
        let box: LayoutID = try page.box("f")
        let font: BrowserFont = page.page.tree.fontFor(try #require(page.page.firstElement(id: "f")).ref.id, zoom: 1)
        #expect(abs(page.page.tree.width(box) - CGFloat(letters) * font.spaceWidth) < 0.1)
        page.expectSettled()
    }

    @Test(arguments: [
        ("foo<b>bar</b>, a", "foobar, a"), ("a<b> </b>c", "a c"), ("a<img width=9> b", "a b"), ("a<img width=9>b", "ab"),
    ])
    func copiedTextHasTheSpacesOfThePage(html: String, expected: String) throws {
        let page: BoxPage = page(html)
        let text: PageText = PageText(tree: page.page.tree)
        let middle: CGFloat = page.page.textPoint("a", offset: 0).y
        let all: Engine.TextRange = try #require(text.range(of: .paragraph, atX: 20, y: middle))
        let span: TextSpan = try #require(text.span(covering: [all]))
        #expect(text.string(in: span) == expected)
    }

    @Test func aNewSpaceMovesTheNextPiece() throws {
        let page: BoxPage = page("foo<b id=b>bar</b><img width=20>c")
        page.page.frame.setJSRuntime(JSRuntime(frame: page.page.frame))
        for (text, expected): (String, String) in [
            (" bar", "foo@0 bar@38 #@67 c@87"), ("bar ", "foo@0 bar@29 #@67 c@87"),
            (" ", "foo@0 #@38 c@58"), ("bar", "foo@0 bar@29 #@58 c@78"),
        ] {
            page.page.frame.js.run(script: "test", code: "document.getElementById('b').firstChild.data = '\(text)'")
            page.page.frame.render()
            page.expectSettled()
            #expect(try shown(page) == expected)
        }
    }
}
