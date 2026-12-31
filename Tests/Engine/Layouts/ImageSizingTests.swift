import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ImageSizingTests {
    private static let baseRules: String = """
        html { width: 400px; }
        body { display: block; }
        p { display: block; }
        """

    private func page(_ attributes: String = "", _ css: String, loaded: Bool = true) throws -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<p><img id=\"i\" \(attributes)></p>", rules: Self.baseRules + css)
        guard loaded else { return page }
        let image: ElementRef = try #require(page.firstElement(id: "i"))
        image.dom.setPageImage(PageImage(image: makeTestImage(width: 200, height: 100), isReadable: true), of: image.id)
        LayoutInvalidation.imageChanged(image.ref)
        page.frame.setNeedsRender()
        page.frame.render()
        return page
    }

    private func size(_ page: LayoutTestPage) throws -> Size {
        let element: ElementRef = try #require(page.firstElement(id: "i"))
        let id: LayoutID = try #require(page.firstEmbedID(in: element))
        guard case .image(let data) = page.tree[embed: id] else {
            Issue.record("not an image")
            return .zero
        }
        return Size(width: page.tree.width(id), height: data.imageHeight)
    }

    private func expect(_ actual: Size, _ width: CGFloat, _ height: CGFloat, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(actual.width - width) < 0.001, sourceLocation: sourceLocation)
        #expect(abs(actual.height - height) < 0.001, sourceLocation: sourceLocation)
    }

    // MARK: - CSS sizes

    @Test(arguments: [
        ("", 200, 100), ("width: 50px", 50, 25), ("width: 50%", 200, 100), ("width: 25%", 100, 50), ("width: calc(100% - 100px)", 300, 150),
        ("width: 110%", 440, 220), ("height: 50px", 100, 50), ("height: 26px; width: auto", 52, 26), ("width: 60px; height: 60px", 60, 60),
        ("width: 300px; max-width: 100px", 100, 50), ("width: 50%; max-width: 25%", 100, 50), ("width: 300px; height: 80px; max-width: 100px", 100, 80),
        ("height: 200px; max-width: 100px", 100, 200), ("max-width: 25%", 100, 50), ("max-width: calc(50% - 100px)", 100, 50),
        ("width: 60px; aspect-ratio: 1 / 1", 60, 60), ("height: 60px; aspect-ratio: 1 / 1", 60, 60), ("height: 50%", 200, 100),
        ("width: 100px; box-sizing: border-box; padding: 10px", 80, 40), ("width: 100px; padding: 10px", 100, 50),
        ("width: calc(10px - 50px)", 0, 0), ("width: nonsense", 200, 100),
    ])
    func cssSizesTheImage(css: String, width: CGFloat, height: CGFloat) throws {
        expect(try size(page("", "img { \(css) }")), width, height)
    }

    // CSS 2.1 §10.4: the table of limits that keeps the shape of an image.
    @Test(arguments: [
        ("max-height: 50px", 100, 50), ("max-width: 100px; max-height: 20px", 40, 20), ("max-width: 40px; max-height: 50px", 40, 20), ("min-width: 300px", 300, 150), ("min-height: 200px", 400, 200), ("min-width: 300px; min-height: 200px", 400, 200),
        ("min-width: 300px; max-height: 100px", 300, 100), ("max-width: 50px; min-height: 60px", 50, 60), ("min-height: 200px; max-width: 300px", 300, 200), ("max-width: 100px; min-width: 150px", 150, 75), ("max-height: 50%", 200, 100), ("min-width: 150%", 600, 300),
        ("width: 300px; max-height: 50px", 300, 50), ("height: 300px; max-height: 50px", 100, 50), ("height: 10px; min-height: 50px", 100, 50), ("width: 50px; min-width: 100px", 100, 50), ("width: 10px; height: 10px; min-width: 20px; min-height: 30px", 20, 30),
        ("max-height: 50px; box-sizing: border-box; padding: 10px", 60, 30),
    ])
    func theLimitsKeepTheShape(css: String, width: CGFloat, height: CGFloat) throws {
        expect(try size(page("", "img { \(css) }")), width, height)
    }

    @Test func variablesInCalcSizeEachLogo() throws {
        let page: LayoutTestPage = try page(#"style="--w: 3""#, "p { --h: 20px } img { width: calc(var(--h) * var(--w)); height: auto; max-width: 100% }")

        expect(try size(page), 60, 30)
    }

    // MARK: - Size attributes

    // HTML §15.4.3: the attributes are presentational hints, so any CSS declaration wins.
    @Test(arguments: [
        (#"width="80""#, "", 80, 40), (#"height="50""#, "", 100, 50), (#"width="80" height="80""#, "", 80, 80),
        (#"width="80" height="80""#, "height: auto", 80, 40), (#"width="80" height="80""#, "width: auto", 160, 80),
        (#"width="80" height="80""#, "width: 40px; height: auto", 40, 20), (#"width="80" height="80""#, "width: 40px", 40, 80),
        (#"width="1920" height="1423""#, "max-width: 100%; height: auto", 400, 200), (#"width="50%""#, "", 200, 100),
        (#"width=" 80px""#, "", 80, 40), (#"width="80.5""#, "", 80.5, 40.25), (#"width="abc""#, "", 200, 100), (#"width="-5""#, "", 200, 100),
        (#"width="1e3""#, "", 1, 0.5), (#"width="0""#, "", 0, 0), (#"width="80" style="width: 20px""#, "", 20, 10),
    ])
    func attributesAreTheWeakestRule(attributes: String, css: String, width: CGFloat, height: CGFloat) throws {
        expect(try size(page(attributes, "img { \(css) }")), width, height)
    }

    // HTML §15.4.3: both attributes together also give the aspect ratio, used until the image has loaded.
    @Test func attributesReserveTheShapeBeforeTheImageLoads() throws {
        let page: LayoutTestPage = try page(#"width="800" height="400""#, "img { width: 100px; height: auto }", loaded: false)

        expect(try size(page), 100, 50)
    }

    @Test func attributesDoNotSizeOtherElements() throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<p id="x" width="50">a</p>"#, rules: Self.baseRules)
        let element: ElementRef = try #require(page.firstElement(id: "x"))
        let block: LayoutID = try #require(page.firstBlockID(in: element))

        #expect(page.tree.width(block) == 400)
    }

    // MARK: - Changes

    @Test(arguments: [("width", "60px", 60, 30), ("height", "20px", 40, 20), ("width", "10%", 40, 20)])
    func aStyleChangeMovesWhatFollows(property: String, value: String, width: CGFloat, height: CGFloat) throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<p><img id="i"><img id="b" width="10" height="10"> text</p>"#, rules: Self.baseRules)
        let image: ElementRef = try #require(page.firstElement(id: "i"))
        image.dom.setPageImage(PageImage(image: makeTestImage(width: 200, height: 100), isReadable: true), of: image.id)
        LayoutInvalidation.imageChanged(image.ref)
        page.frame.setNeedsRender()
        page.frame.render()

        setInlineStyle(image, property: property, value: value)
        page.frame.setNeedsRender()
        page.frame.render()

        expect(try size(page), width, height)
        expectAllLayoutFieldsClean(try #require(page.frame.document))
        expectIncrementalMatchesFull(page)
    }

    @Test func aPercentageFollowsTheViewport() throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<p>before <img id="i"> after</p>"#,
            rules: "body { display: block; } p { display: block; } img { width: 50%; }"
        )
        let before: Size = try size(page)

        page.frame.setViewport(width: 300, height: page.frame.frameHeight)
        page.frame.setNeedsViewportResize()
        page.frame.render()

        #expect(try size(page).width < before.width)
        expectIncrementalMatchesFull(page)
    }

    @Test func scriptsCanChangeTheAttribute() throws {
        let page: LayoutTestPage = try page(#"width="80""#, "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))

        page.frame.js.run(script: "s", code: "document.querySelectorAll('img')[0].setAttribute('width', '40')")
        page.frame.render()

        expect(try size(page), 40, 20)
    }
}
