import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StyleResultTests {
    private func cascade(_ css: String) -> StyleCascade {
        let rules: [RuleIndex.Rule] = CSSParser(css).parse().rules
        return StyleCascade(
            rules: TreeRules(document: RuleIndex(rules: CascadeOrder.sorted(rules)), userAgent: RuleIndex(rules: []), shadows: [:]),
            media: MediaFeatures(
                preferences: ColorPreferences(prefersDark: false, usesForcedColors: false),
                viewport: Size(width: 800, height: 600),
                resolution: 1
            ),
            scope: nil
        )
    }

    private func input(_ page: DOMBuilder, _ css: String) -> StyleInput {
        return page.dom.styleInput(snapshot: StyleSnapshotBuilder.build(dom: page.dom), cascade: cascade(css))
    }

    private func color(_ name: String) -> BrowserColor {
        return BrowserColor(cssName: name)
    }

    @Test func theDocumentIsUntouchedUntilTheResultIsInstalled() {
        let page: DOMBuilder = DOMBuilder()
        let box: NodeID = page.element("div", ["class": "a"], in: page.dom.root)
        let epoch: UInt64 = page.dom.styleEpoch

        let result: StyleResult = applyStyle(input(page, ".a { color: red; }"))

        #expect(page.dom[style: box].computed == .initial)
        #expect(page.dom.styleRevision(of: box) == 0)
        #expect(page.dom.styleEpoch == epoch)
        let slot: Int? = result.styled.slot(of: box.index)
        #expect(slot.map({ result.styled.fields[$0].computed.text.color }) == color("red"))

        page.dom.install(result)
        #expect(page.dom[style: box].computed.text.color == color("red"))
        #expect(page.dom.styleEpoch > epoch)
    }

    @Test func aChildReadsTheNewStyleOfItsParentFromTheSamePass() throws {
        let page: DOMBuilder = DOMBuilder()
        let outer: NodeID = page.element("div", ["class": "a"], in: page.dom.root)
        let inner: NodeID = page.element("p", in: outer)
        let text: NodeID = page.text("word", in: inner)

        let result: StyleResult = applyStyle(input(page, ".a { color: red; --x: 3px; } p { width: var(--x); }"))

        for id: NodeID in [outer, inner, text] {
            let slot: Int = try #require(result.styled.slot(of: id.index))
            #expect(result.styled.fields[slot].computed.text.color == color("red"))
        }
        let slot: Int = try #require(result.styled.slot(of: inner.index))
        #expect(result.styled.fields[slot].computed.box.size.width == .px(3))
        #expect(result.applied.nodes.firstIndex(of: outer)! < result.applied.nodes.firstIndex(of: inner)!)
    }

    @Test func installingTheSameStylesTwiceChangesNothing() {
        let page: DOMBuilder = DOMBuilder()
        let box: NodeID = page.element("div", ["class": "a"], in: page.dom.root)
        let result: StyleResult = applyStyle(input(page, ".a { color: red; width: 5px; }"))

        page.dom.install(result)
        let epoch: UInt64 = page.dom.styleEpoch
        let revision: UInt64 = page.dom.styleRevision(of: box)
        let style: ComputedStyle = page.dom[style: box].computed
        page.dom.install(result)

        #expect(page.dom.styleEpoch == epoch)
        #expect(page.dom.styleRevision(of: box) == revision)
        #expect(page.dom[style: box].computed == style)
    }

    @Test func marksSetAfterTheInputWasTakenSurviveTheInstall() {
        let page: DOMBuilder = DOMBuilder()
        let first: NodeID = page.element("div", in: page.dom.root)
        let second: NodeID = page.element("div", in: page.dom.root)
        let taken: StyleInput = input(page, "div { color: red; }")
        #expect(!page.dom[marks: first].isDirty)

        page.dom[marks: second].markAll()
        page.dom[marks: second].markDirtyDescendants()
        let later: NodeID = page.element("p", in: page.dom.root)
        page.dom.install(applyStyle(taken))

        #expect(page.dom[marks: second].isDirty)
        #expect(page.dom[marks: second].hasDirtyDescendant)
        #expect(!page.dom[marks: first].isDirty)
        #expect(page.dom[marks: later].isDirty)
        #expect(page.dom[style: first].computed.text.color == color("red"))
    }

    @Test func aNodeThePassDoesNotReachKeepsItsMarks() {
        let page: DOMBuilder = DOMBuilder()
        page.element("div", in: page.dom.root)
        let loose: NodeID = page.element("div")

        let result: StyleResult = applyStyle(input(page, "div { color: red; }"))
        page.dom.install(result)

        #expect(page.dom[marks: loose].isDirty)
        #expect(page.dom[style: loose].computed == .initial)
    }

    @Test func aChangeOfTheRootFontSizeRestylesWhatReadsIt() throws {
        let page: DOMBuilder = DOMBuilder()
        let root: NodeID = page.element("html", in: page.dom.root)
        let box: NodeID = page.element("div", ["class": "r"], in: root)
        let css: String = ".r { width: 2rem; }"
        page.dom.install(applyStyle(input(page, css)))
        #expect(page.dom[style: box].computed.box.size.width == .px(32))

        let rules: StyleCascade = cascade("html { font-size: 20px; } " + css)
        page.dom[marks: root].markAll()
        page.dom[marks: page.dom.root].markAll()
        page.dom[marks: page.dom.root].markDirtyDescendants()
        let changed: StyleResult = applyStyle(page.dom.styleInput(snapshot: StyleSnapshotBuilder.build(dom: page.dom), cascade: rules))
        #expect(page.dom[style: box].computed.box.size.width == .px(32))
        page.dom.install(changed)

        #expect(page.dom[style: box].computed.box.size.width == .px(40))
        #expect(!page.dom[marks: box].isDirty)
    }

    @Test func aNodeThatIsOnlyPassedThroughKeepsItsStyle() {
        let page: DOMBuilder = DOMBuilder()
        let outer: NodeID = page.element("div", in: page.dom.root)
        let inner: NodeID = page.element("p", in: outer)
        page.dom.install(applyStyle(input(page, "div { font-size: 10px; }")))
        page.dom.set(.length(24), for: .fontSize, of: outer)
        page.dom[marks: inner].markAll()
        page.dom[marks: outer].markDirtyDescendants()
        page.dom[marks: page.dom.root].markDirtyDescendants()

        page.dom.install(applyStyle(page.dom.styleInput(snapshot: StyleSnapshotBuilder.build(dom: page.dom), cascade: cascade("div { font-size: 10px; }"))))

        #expect(page.dom[style: outer].computed.text.font.size == 24)
        #expect(page.dom[style: inner].computed.text.font.size == 24)
    }
}
