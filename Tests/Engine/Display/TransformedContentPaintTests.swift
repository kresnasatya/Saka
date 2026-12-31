import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TransformedContentPaintTests {
    private static let rules: String = """
        body, div, p { display: block; }
        .far { height: 5000px; }
        .up { transform: translate(0px, -4900px); }
        .mark { height: 10px; background-color: orange; }
        """

    // MARK: - Still transforms

    @Test func whatIsInsideAnElementMovedIntoTheWindowPaints() {
        let page: LayoutTestPage = Self.page(#"<div class="far"></div><div class="up"><div class="mark"></div><p>moved</p></div>"#)
        #expect(Self.marks(page) == 1)
        #expect(Self.texts(page) == ["moved"])
    }

    @Test func whatIsInsideAnElementMovedOutOfTheWindowIsLeftOut() {
        let page: LayoutTestPage = Self.page(
            #"<div class="down"><div class="mark"></div><p>moved</p></div>"#, rules: ".down { transform: translate(0px, 5000px); }"
        )
        #expect(Self.marks(page) == 0)
        #expect(Self.texts(page).isEmpty)
    }

    @Test func transformsInsideEachOtherAddUp() {
        let page: LayoutTestPage = Self.page(
            #"<div class="far"></div><div class="half"><div class="half"><div class="mark"></div><p>moved</p></div></div>"#,
            rules: ".half { transform: translate(0px, -2450px); }"
        )
        #expect(Self.marks(page) == 1)
        #expect(Self.texts(page) == ["moved"])
    }

    @Test func onlyTheMovedElementIsShifted() {
        let page: LayoutTestPage = Self.page(#"<div class="far"></div><div class="up"><p>moved</p></div><div class="mark"></div><p>below</p>"#)
        #expect(Self.marks(page) == 0)
        #expect(Self.texts(page) == ["moved"])
    }

    @Test func anInlineBlockMovedIntoTheWindowPaints() {
        let page: LayoutTestPage = Self.page(
            #"<div class="far"></div><p>stays <span class="up tag">moved</span></p>"#, rules: ".tag { display: inline-block; }"
        )
        #expect(Self.texts(page).contains("moved"))
    }

    @Test(arguments: ["inline", "block"])
    func aFieldMovedIntoTheWindowPaints(display: String) {
        let page: LayoutTestPage = Self.page(
            #"<div class="far"></div><p>stays <input class="up field" value="moved"></p>"#, rules: ".field { display: \(display); }"
        )
        #expect(Self.texts(page).contains("moved"))
    }

    // MARK: - Scroll containers

    @Test func aScrollContainerInsideAMovedElementPaintsItsContents() {
        let page: LayoutTestPage = Self.page(
            #"<div class="far"></div><div class="up"><div class="box"><p>moved</p></div></div>"#,
            rules: ".box { height: 100px; overflow: scroll; }"
        )
        #expect(Self.texts(page) == ["moved"])
    }

    @Test func aMovedElementInsideAScrollContainerPaintsItsContents() {
        let page: LayoutTestPage = Self.page(
            #"<div class="box"><div class="near"><div class="mark"></div><p>moved</p></div></div>"#,
            rules: ".box { height: 100px; overflow: scroll; } .near { transform: translate(0px, 20px); }"
        )
        #expect(Self.marks(page) == 1)
        #expect(Self.texts(page) == ["moved"])
    }

    // MARK: - Moving elements

    @Test func whatIsInsideAMovingElementIsReadyBeforeItArrives() throws {
        let page: LayoutTestPage = Self.page(
            #"<div class="far"></div><div id="moving"><div class="mark"></div><p>moved</p></div><div class="mark"></div><p>below</p>"#
        )
        #expect(Self.marks(page) == 0)
        try Self.move("moving", in: page)
        #expect(Self.marks(page) == 1)
        #expect(Self.texts(page) == ["moved"])
    }

    @Test func farBlocksOutsideAMovingElementAreLeftOut() throws {
        let rows: String = (0..<200).map({ "<p>row \($0)</p>" }).joined()
        let page: LayoutTestPage = Self.page(#"<div id="moving"><p>moved</p></div>"# + rows, rules: "p { height: 100px; }")
        profiler.reset()
        Self.paint(page)
        let before: Int = profiler.snapshot()["paint.scene.nodes"]?.count ?? 0

        try Self.move("moving", in: page, profiled: true)

        #expect(before < 100)
        #expect(profiler.snapshot()["paint.scene.nodes"]?.count == before)
    }

    // MARK: - Fixture

    private static func page(_ html: String, rules: String = "") -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: Self.rules + rules)
        paint(page)
        return page
    }

    private static func paint(_ page: LayoutTestPage) {
        page.frame.setNeedsPaint()
        page.frame.paint()
    }

    private static func move(_ id: String, in page: LayoutTestPage, profiled: Bool = false) throws {
        let moving: ElementRef = try #require(page.firstElement(id: id))
        page.frame.addAnimation(TransformAnimation(
            animatedProperty: .transform, oldPoint: .zero, newPoint: Point(x: 0, y: -4900), timing: FrameTiming(totalFrames: 60, easing: .linear)
        ), to: moving.ref)
        if profiled { profiler.reset() }
        paint(page)
    }

    private static func marks(_ page: LayoutTestPage) -> Int {
        let orange: BrowserColor = BrowserColor(cssName: "orange")
        return page.frame.displayList.count(where: { (op: DisplayOp) -> Bool in
            if case .rect(_, let color) = op { return color == orange }
            return false
        })
    }

    private static func texts(_ page: LayoutTestPage) -> [String] {
        return page.frame.displayList.compactMap({ (op: DisplayOp) -> String? in
            if case .text(let text, _, _, _) = op { return text }
            return nil
        })
    }
}
