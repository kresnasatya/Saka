import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FontRelativeLengthTests {
    private func box(_ rules: String) throws -> ComputedStyle {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<div id="outer"><div id="x">text</div></div>"#,
            rules: "body { display: block; } div { display: block; } " + rules
        )
        let element: ElementRef = try #require(page.firstElement(id: "x"))
        return element.style.computed
    }

    @Test func emFollowsTheElementsOwnFontSize() throws {
        let style: ComputedStyle = try box("""
            #outer { font-size: 10px; }
            #x { font-size: 20px; width: 10em; margin-left: 1em; padding-top: 0.5em; }
            """)
        #expect(style.box.size.width == .px(200))
        #expect(style.box.spacing.margin.left == 20)
        #expect(style.box.spacing.padding.top == 10)
    }

    @Test func fontSizeInEmFollowsTheParentFontSize() throws {
        let style: ComputedStyle = try box("#outer { font-size: 10px; } #x { font-size: 2em; }")
        #expect(style.text.font.size == 20)
    }

    @Test(arguments: [
        ("calc(20px * .5)", 10), ("calc(2em + 1px)", 21), ("calc(50% + 1rem)", 21), ("calc(1px - 9px)", 0), ("calc(2 * 3)", 10), ("calc(var(--base) * .9)", 18),
    ] as [(String, CGFloat)])
    func fontSizeReadsCalc(value: String, size: CGFloat) throws {
        let style: ComputedStyle = try box(":root { --base: 20px; } #outer { font-size: 10px; } #x { font-size: \(value); }")
        #expect(abs(style.text.font.size - size) < 0.0001)
    }

    @Test func aCalcFontSizeFollowsItsParent() throws {
        let page: BoxPage = BoxPage("<div id=o><div id=x>text</div></div>", "#x { font-size: calc(1em + 2px); }")
        for size: CGFloat in [10, 30] {
            try page.set("o", "font-size", "\(Int(size))px")
            page.expectSettled()
            #expect(page.page.firstElement(id: "x")?.style.computed.text.font.size == size + 2)
        }
    }

    @Test func emKeepsAFractionalFontSize() throws {
        let style: ComputedStyle = try box("#x { font-size: 66%; width: 10em; }")
        let width: CGFloat = try #require(style.box.size.width?.fixed)
        #expect(abs(width - 105.6) < 0.0001)
    }

    @Test func exIsTheFontsXHeight() throws {
        let style: ComputedStyle = try box("#x { font-size: 100px; width: 1ex; }")
        let font: BrowserFont = getFont(size: 100, weight: "normal", style: "roman", family: "serif")
        let width: CGFloat = try #require(style.box.size.width?.fixed)
        #expect(abs(width - font.xHeight) < 0.0001)
    }

    @Test func chIsTheAdvanceOfZero() throws {
        let style: ComputedStyle = try box("#x { font-size: 100px; width: 1ch; }")
        let font: BrowserFont = getFont(size: 100, weight: "normal", style: "roman", family: "serif")
        let width: CGFloat = try #require(style.box.size.width?.fixed)
        #expect(abs(width - font.measure("0")) < 0.0001)
    }

    // CSS Values 4 §6.1.1
    @Test(arguments: [("1", 40), ("30px", 60), ("150%", 60), ("calc(1em + 5px)", 50)] as [(String, CGFloat)])
    func lhIsTheLineHeight(lineHeight: String, width: CGFloat) throws {
        let style: ComputedStyle = try box("#x { font-size: 20px; line-height: \(lineHeight); width: 2lh; }")
        #expect(style.box.size.width == .px(width))
    }

    @Test func lhOfANormalLineIsTheFontsOwn() throws {
        let style: ComputedStyle = try box("#x { font-size: 20px; height: 1lh; }")
        #expect(style.box.size.height == .px(getFont(size: 20, weight: "normal", style: "roman", family: "serif").linespace))
    }

    @Test func aLengthInLhFollowsTheLineHeight() throws {
        let page: BoxPage = BoxPage("<div id=o><div id=x>text</div></div>", "#x { height: 2lh; }")
        for height: CGFloat in [10, 30] {
            try page.set("o", "line-height", "\(Int(height))px")
            page.expectSettled()
            #expect(page.page.firstElement(id: "x")?.style.computed.box.size.height == .px(height * 2))
        }
    }

    @Test func negativeMarginInEx() throws {
        let style: ComputedStyle = try box("#x { width: 1ex; margin-right: -28ex; }")
        let ex: CGFloat = try #require(style.box.size.width?.fixed)
        #expect(ex > 0)
        #expect(abs(style.box.spacing.margin.right + 28 * ex) < 0.0001)
    }

    @Test func unknownUnitsStayUnset() throws {
        let style: ComputedStyle = try box("#x { width: 2vmin; height: em; margin-left: 1.5rlh; }")
        #expect(style.box.size.width == nil)
        #expect(style.box.size.height == nil)
        #expect(style.box.spacing.margin.left == 0)
    }

    @Test func emMarginFollowsAnInheritedFontSizeChangeOnResize() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<div id="outer"><div id="x">text</div></div>"#,
            rules: """
                body { display: block; } div { display: block; }
                #outer { font-size: 10px; }
                @media (min-width: 600px) { #outer { font-size: 20px; } }
                #x { margin-left: 2em; }
                """
        )
        let x: ElementRef = try #require(page.firstElement(id: "x"))
        #expect(x.style.computed.box.spacing.margin.left == 40)

        page.frame.setViewport(width: 400, height: page.frame.frameHeight)
        page.frame.setNeedsViewportResize()
        page.frame.render()

        #expect(x.style.computed.text.font.size == 10)
        #expect(x.style.computed.box.spacing.margin.left == 20)
    }

    @Test func remFollowsTheRootFontSize() throws {
        let style: ComputedStyle = try box("""
            html { font-size: 10px; }
            #outer { font-size: 30px; }
            #x { width: 3rem; font-size: 2rem; }
            """)
        #expect(style.box.size.width == .px(30))
        #expect(style.text.font.size == 20)
    }

    @Test func remOnTheRootElement() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<div id="x">text</div>"#,
            rules: "html { display: block; font-size: 2rem; width: 10rem; }"
        )
        let root: ElementRef = try #require(page.firstElement(tag: "html"))
        #expect(root.style.computed.text.font.size == 32)
        #expect(root.style.computed.box.size.width == .px(320))
    }

    @Test func remFollowsARootFontChangePastAFixedFontSize() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<div id="outer"><div id="x">text</div></div>"#,
            rules: """
                body { display: block; } div { display: block; }
                html { font-size: 10px; }
                @media (min-width: 600px) { html { font-size: 20px; } }
                #outer { font-size: 12px; }
                #x { margin-left: 2rem; }
                """
        )
        let x: ElementRef = try #require(page.firstElement(id: "x"))
        #expect(x.style.computed.box.spacing.margin.left == 40)

        page.frame.setViewport(width: 400, height: page.frame.frameHeight)
        page.frame.setNeedsViewportResize()
        page.frame.render()

        #expect(x.style.computed.text.font.size == 12)
        #expect(x.style.computed.box.spacing.margin.left == 20)
    }
}
