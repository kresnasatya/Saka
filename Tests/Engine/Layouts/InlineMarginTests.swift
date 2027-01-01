import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// CSS 2.1 §8.3 and §8.6: the left and right margins of an inline box push the text around it away.
@Suite(.serialized)
@MainActor
struct InlineMarginTests {
    private static let rules: String = """
        #x { width: 300px; font-family: monospace; font-size: 16px; }
        #b { margin: 7px 5px 7px 9px; border: 2px solid red; }
        """

    private func page(_ html: String, css: String = "") -> BoxPage {
        return BoxPage("<div id=x>\(html)</div>", Self.rules + css)
    }

    private func starts(_ page: BoxPage) throws -> [[Int]] {
        let tree: LayoutTree = page.page.tree
        let left: CGFloat = tree.x(try page.box("x"))
        return page.page.lineIDs(in: try #require(page.page.firstElement(id: "x"))).map({ (line: LayoutID) -> [Int] in
            tree.childrenIDs(of: line).map({ Int((tree.x($0) - left).rounded()) })
        })
    }

    private func boxes(_ page: BoxPage) throws -> [[Int]] {
        let tree: LayoutTree = page.page.tree
        let left: CGFloat = tree.x(try page.box("x"))
        return page.page.lineIDs(in: try #require(page.page.firstElement(id: "x"))).flatMap({ (line: LayoutID) -> [[Int]] in
            tree[line: line].inlineBoxes.fragments.map({ (fragment: InlineBoxFragment) -> [Int] in
                [fragment.rect.left, fragment.rect.right].map({ Int(($0 + tree.x(line) - left).rounded()) })
            })
        })
    }

    @Test(arguments: [
        ("a<b id=b>x</b>b", "", [[0, 21, 37]], [[19, 32]]),
        ("a <b id=b>x</b> b", "", [[0, 30, 56]], [[28, 42]]),
        ("aaaaaaaaaaaaaaaaaaaaaaa <b id=b>bb bbbb</b> cc", "", [[0, 241], [0, 55]], [[239, 261], [0, 40]]),
        ("aaaaaaaaaaaaaaaaaaaaaaa <b id=b>bb bbbb</b> cc", "#b { direction: rtl; }", [[0, 230], [11, 59]], [[230, 252], [9, 49]]),
        ("a<b id=b>x</b>b", "#b { border: none; background: red; }", [[0, 19, 33]], [[19, 28]]),
    ] as [(String, String, [[Int]], [[Int]])])
    func theTextStandsOutsideOfTheMargins(html: String, css: String, texts: [[Int]], rects: [[Int]]) throws {
        let page: BoxPage = page(html, css: css)
        page.expectSettled()
        #expect(try starts(page) == texts)
        #expect(try boxes(page) == rects)
    }

    @Test func aFloatMakesRoomForTheMargins() throws {
        let page: BoxPage = page("<p id=f>a<b id=b>x</b></p>", css: "#f { float: left; }")
        #expect(Int(page.page.tree.width(try page.box("f")).rounded()) == 37)
        page.expectSettled()
    }

    // CSS 2.1 §8.3 and §9.2.1.1: the margins of the first element of a run are not those of the anonymous block around it.
    @Test(arguments: [
        "<b id=e>x</b>", "<b id=e style='padding: 6px 0'>x</b>", "<bdi id=e style='display: inline-block'>x</bdi>", "<img id=e width=20 height=10>", "<i id=e style='float: left; padding: 6px'>x</i>",
    ])
    func aRunBesideBlocksHasNoMargins(html: String) throws {
        let page: BoxPage = page("<p id=k></p>\(html) text<p id=n>below</p>")
        let parent: LayoutID = try page.box("x")
        for margin: String in ["0", "20px 0 30px", "-5px 0", "10%", "0 0 7px"] {
            try page.set("e", "margin", margin)
            page.expectSettled()
            let tree: LayoutTree = page.page.tree
            let run: LayoutID = try #require(tree.childrenIDs(of: parent).first(where: { tree.hasExtraNodes($0) }))
            let below: Rect = tree.selfRect(try page.box("n"))
            #expect(tree.y(run) == tree.selfRect(try page.box("k")).bottom, "\(margin)")
            #expect(abs(below.top - tree.y(run) - tree.height(run)) < 0.01, "\(margin)")
            #expect(abs(tree.selfRect(parent).bottom - below.bottom) < 0.01, "\(margin)")
        }
    }

    @Test(arguments: ["20px 0 30px", "10%"])
    func aMarginAboveAndBelowAnInlineBoxDoesNothing(margin: String) throws {
        let page: BoxPage = page("<p id=k></p><b id=e>x</b> text<p id=n>below</p>")
        let before: [CGFloat] = try page.place("n")
        try page.set("e", "margin", margin)
        #expect(try page.place("n") == before)
    }

    @Test func aNewMarginMovesTheText() throws {
        let page: BoxPage = page("a<b id=b>x</b>b", css: "#b { border: none; margin: 0; }")
        #expect(try starts(page) == [[0, 10, 19]])
        try page.set("b", "margin-right", "6px")
        page.expectSettled()
        #expect(try starts(page) == [[0, 10, 25]])
        try page.set("b", "margin-right", "0px")
        page.expectSettled()
        #expect(try starts(page) == [[0, 10, 19]])
    }
}
