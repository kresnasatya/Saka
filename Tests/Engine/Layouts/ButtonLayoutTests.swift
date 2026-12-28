import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ButtonLayoutTests {
    private static let baseRules: String = """
        html { width: 600px; }
        body { display: block; }
        p { display: block; }
        button { font-size: 16px; padding: 2px 7px; border: 1px solid black; }
        """

    private func page(_ html: String, rules: String = "") -> LayoutTestPage {
        return LayoutTestPage(html: html, rules: Self.baseRules + rules)
    }

    private func button(_ page: LayoutTestPage) throws -> LayoutID {
        let element: ElementRef = try #require(page.firstElement(tag: "button"))
        return try #require(page.embedID(in: element, .button))
    }

    private func labelLines(_ page: LayoutTestPage, _ button: LayoutID) -> [[LayoutID]] {
        return page.tree.childrenIDs(of: button).map({ line in
            page.tree.childrenIDs(of: line).filter({ page.tree.isText($0) })
        })
    }

    private func word(_ page: LayoutTestPage, _ text: String, in button: LayoutID) throws -> LayoutID {
        return try #require(labelLines(page, button).joined().first(where: { page.tree.textString($0) == text }))
    }

    private func boxWidth(_ page: LayoutTestPage, _ button: LayoutID) -> CGFloat {
        let box: Rect = page.tree.selfRect(button)
        return box.right - box.left
    }

    @Test func buttonShrinksToItsLabel() throws {
        let page: LayoutTestPage = page(#"<p><button>Go</button></p>"#)
        let button: LayoutID = try button(page)
        let font: BrowserFont = page.tree.font(button)

        #expect(page.tree.width(button) == font.measure("Go"))
        #expect(boxWidth(page, button) == font.measure("Go") + 16)
    }

    // CSS 2.1 §10.3.9 and §10.4
    @Test(arguments: [
        ("width: 200px", 216), ("width: 200px; box-sizing: border-box", 200), ("width: 50%", 316), ("min-width: 100px", 116), ("width: 200px; max-width: 80px", 96), ("width: 100px; zoom: 2", 216), ("display: block; width: 200px", 216), ("float: left; width: 200px", 216), ("position: absolute; width: 200px", 216),
    ] as [(String, CGFloat)])
    func aWrittenWidthCounts(css: String, width: CGFloat) throws {
        let page: LayoutTestPage = page(#"<p><button style="\#(css)">Go</button> after</p>"#)
        let button: LayoutID = try button(page)
        #expect(boxWidth(page, button) == width)
        let word: LayoutID = try word(page, "Go", in: button)
        #expect(abs(page.tree.x(word) - page.tree.x(button) - max(0, (page.tree.width(button) - page.tree.font(word).measure("Go")) / 2)) < 0.01)
        expectAllLayoutFieldsClean(page.tree)
        expectIncrementalMatchesFull(page)
    }

    // CSS 2.1 §10.6.2 and §10.7, and HTML §15.5.3: the label stays in the middle of the button.
    @Test(arguments: [
        ("height: 60px", 66), ("height: 60px; box-sizing: border-box", 60), ("min-height: 50px", 56), ("height: 60px; max-height: 40px", 46), ("height: 30px; zoom: 2", 66), ("display: block; height: 60px", 66), ("float: left; height: 60px", 66), ("position: absolute; height: 60px", 66),
    ] as [(String, CGFloat)])
    func aWrittenHeightCounts(css: String, height: CGFloat) throws {
        let page: LayoutTestPage = page(#"<p id="p">x <button style="\#(css)">Go</button> after</p><p id="n">next</p>"#)
        let button: LayoutID = try button(page)
        let box: Rect = page.tree.selfRect(button)
        #expect(box.bottom - box.top == height)
        let word: LayoutID = try word(page, "Go", in: button)
        let line: LayoutID = try #require(page.tree.parentID(of: word))
        #expect(abs((page.tree.y(line) + page.tree.height(line) / 2) - (box.top + box.bottom) / 2) < 0.01)
        if !css.contains("float"), !css.contains("absolute") {
            #expect(page.tree.y(try #require(page.firstElement(id: "n")?.ref.layoutID)) >= box.bottom)
        }
        expectAllLayoutFieldsClean(page.tree)
        expectIncrementalMatchesFull(page)
    }

    @Test func aWrittenWidthCanChange() throws {
        let page: LayoutTestPage = page(#"<p><button>Go now</button> after</p>"#)
        let element: ElementRef = try #require(page.firstElement(tag: "button"))
        for (property, value): (String, String) in [("width", "200px"), ("width", "10%"), ("height", "70px"), ("min-height", "90px"), ("height", "auto"), ("min-height", "0"), ("min-width", "90px"), ("max-width", "5px"), ("min-width", "auto"), ("width", "auto"), ("max-width", "none")] {
            setInlineStyle(element, property: property, value: value)
            page.frame.setNeedsStyle(element.ref)
            page.frame.render()
            expectAllLayoutFieldsClean(page.tree)
            expectIncrementalMatchesFull(page)
        }
    }

    @Test func labelWithSeveralWordsStaysOnOneLine() throws {
        let page: LayoutTestPage = page(#"<p><button>Save all changes</button></p>"#)
        let button: LayoutID = try button(page)
        let font: BrowserFont = page.tree.font(button)
        let expected: CGFloat = font.measure("Save") + font.spaceWidth
            + font.measure("all") + font.spaceWidth
            + font.measure("changes")

        #expect(labelLines(page, button).count == 1)
        #expect(page.tree.width(button) == expected)
    }

    @Test func labelKeepsTheOrderOfNestedElements() throws {
        let page: LayoutTestPage = page(#"<p><button>a <b>b <i>c<br>d <u>e</u></i> <input> f</b> g <b>h</b> i</button></p>"#)
        let button: LayoutID = try button(page)
        let label: [[String]] = page.tree.childrenIDs(of: button).map({ (line: LayoutID) -> [String] in
            page.tree.childrenIDs(of: line).map({ page.tree.isText($0) ? page.tree.textString($0) : "input" })
        })

        #expect(label == [["a", "b", "c"], ["d", "e", "input", "f", "g", "h", "i"]])
    }

    @Test func shorterLineIsCenteredInTheButton() throws {
        let page: LayoutTestPage = page(#"<p><button>Delete everything<br>OK</button></p>"#)
        let button: LayoutID = try button(page)
        let font: BrowserFont = page.tree.font(button)
        let ok: LayoutID = try word(page, "OK", in: button)
        let delete: LayoutID = try word(page, "Delete", in: button)

        #expect(labelLines(page, button).count == 2)
        #expect(page.tree.x(delete) == page.tree.x(button))
        #expect(page.tree.x(ok) - page.tree.x(button) == (page.tree.width(button) - font.measure("OK")) / 2)
    }

    @Test func narrowParagraphWrapsTheLabelInsideIt() throws {
        let page: LayoutTestPage = page(
            #"<p id="narrow"><button>alpha beta gamma delta</button></p>"#,
            rules: "#narrow { width: 120px; }"
        )
        let button: LayoutID = try button(page)
        let paragraph: ElementRef = try #require(page.firstElement(id: "narrow"))
        let block: LayoutID = try #require(page.layoutID(of: paragraph))

        #expect(labelLines(page, button).count > 1)
        #expect(boxWidth(page, button) == page.tree.width(block))
        for line in labelLines(page, button) {
            let last: LayoutID = try #require(line.last)
            let end: CGFloat = page.tree.x(last) + page.tree.font(last).measure(page.tree.textString(last))
            #expect(end <= page.tree.x(button) + page.tree.width(button))
        }
    }

    @Test func wordAfterTheButtonFollowsItsWidth() throws {
        let page: LayoutTestPage = page(#"<p><button>Go</button> after</p>"#)
        let button: LayoutID = try button(page)
        let paragraph: ElementRef = try #require(page.firstElement(tag: "p"))
        let after: LayoutID = try #require(page.firstLayoutID(in: paragraph, where: { id, tree in
            tree.isText(id) && tree.textString(id) == "after"
        }))

        #expect(page.tree.x(after) == page.tree.selfRect(button).right + page.tree.font(button).spaceWidth)
    }

    @Test func inputInsideTheLabelKeepsTheLabelOnOneLine() throws {
        let page: LayoutTestPage = page(
            #"<p><button>Pick <input type="checkbox"> this</button></p>"#,
            rules: "input { font-size: 30px; }"
        )
        let button: LayoutID = try button(page)
        let this: LayoutID = try word(page, "this", in: button)
        let checkbox: ElementRef = try #require(page.firstElement(tag: "input"))
        let input: LayoutID = try #require(page.firstEmbedID(in: checkbox))

        #expect(page.tree.x(this) == page.tree.selfRect(input).right + page.tree.font(this).spaceWidth)

        #expect(page.tree.childrenIDs(of: button).count == 1)
        #expect(page.tree.x(this) + page.tree.font(this).measure("this") == page.tree.x(button) + page.tree.width(button))
    }

    @Test func fontChangeInsideTheLabelResizesTheButton() throws {
        let page: LayoutTestPage = page(#"<p><button>Go <b id="inner">on</b></button> after</p>"#)
        let inner: ElementRef = try #require(page.firstElement(id: "inner"))
        let before: CGFloat = page.tree.width(try button(page))

        setInlineStyle(inner, property: "font-size", value: "32px")
        page.frame.setNeedsStyle(inner.ref)
        page.frame.render()

        #expect(page.tree.width(try button(page)) > before)
        expectIncrementalMatchesFull(page)
    }

    @Test func editingTheLabelResizesTheButton() throws {
        let page: LayoutTestPage = page(#"<p><button>Go</button> after</p>"#)
        let element: ElementRef = try #require(page.firstElement(tag: "button"))
        let text: TextRef = try #require(element.children.first?.text)
        let before: CGFloat = page.tree.width(try button(page))

        text.append(" further")
        page.frame.setNeedsRender()
        page.frame.render()

        let button: LayoutID = try button(page)
        let font: BrowserFont = page.tree.font(button)
        #expect(page.tree.width(button) > before)
        #expect(page.tree.width(button) == font.measure("Go") + font.spaceWidth + font.measure("further"))
        expectIncrementalMatchesFull(page)
    }

    @Test func fontSizeChangeResizesTheButton() throws {
        let page: LayoutTestPage = page(#"<p><button>Go</button> after</p>"#)
        let element: ElementRef = try #require(page.firstElement(tag: "button"))

        setInlineStyle(element, property: "font-size", value: "24px")
        page.frame.setNeedsStyle(element.ref)
        page.frame.render()

        let button: LayoutID = try button(page)
        #expect(page.tree.width(button) == page.tree.font(button).measure("Go"))
        expectIncrementalMatchesFull(page)
    }

    @Test func narrowingTheParagraphWrapsTheLabel() throws {
        let page: LayoutTestPage = page(#"<p id="box"><button>alpha beta gamma delta</button></p>"#)
        let paragraph: ElementRef = try #require(page.firstElement(id: "box"))
        #expect(labelLines(page, try button(page)).count == 1)

        setInlineStyle(paragraph, property: "width", value: "120px")
        page.frame.setNeedsStyle(paragraph.ref)
        page.frame.render()

        #expect(labelLines(page, try button(page)).count > 1)
        expectIncrementalMatchesFull(page)
    }
}
