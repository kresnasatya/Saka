import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct LayoutInputsFromValuesTests {
    private func result(_ page: DOMBuilder, _ css: String) -> StyleResult {
        let rules: [RuleIndex.Rule] = CSSParser(css).parse().rules
        let cascade: StyleCascade = StyleCascade(
            rules: TreeRules(document: RuleIndex(rules: CascadeOrder.sorted(rules)), userAgent: RuleIndex(rules: []), shadows: [:]),
            media: MediaFeatures(
                preferences: ColorPreferences(prefersDark: false, usesForcedColors: false),
                viewport: Size(width: 800, height: 600),
                resolution: 1
            ),
            scope: nil
        )
        return applyStyle(page.dom.styleInput(snapshot: StyleSnapshotBuilder.build(dom: page.dom), cascade: cascade))
    }

    @Test func inputsTakeTheirStyleFromThePassBeforeThePage() {
        let page: DOMBuilder = DOMBuilder()
        let box: NodeID = page.element("div", ["class": "a"], in: page.dom.root)
        let text: NodeID = page.text("word", in: box)
        let made: StyleResult = result(page, ".a { color: red; font-size: 30px; }")
        let changes: LayoutDomChanges = LayoutDomChanges.collect(dom: page.dom, previous: nil)
        var columns: StyleColumns = StyleColumns(result: made, styles: page.dom.styleColumn)

        let inputs: LayoutInputs = LayoutInputsBuilder.apply(changes, previous: nil, styles: &columns)

        #expect(inputs.style(box).text.color == BrowserColor(cssName: "red"))
        #expect(inputs.font(text).size == 30)
        #expect(page.dom[style: box].computed == .initial)
    }

    @Test func onlyNodesChangedSinceTheLastInputsAreCollected() {
        let page: DOMBuilder = DOMBuilder()
        let first: NodeID = page.element("div", in: page.dom.root)
        page.element("div", in: page.dom.root)
        let before: LayoutInputs = LayoutInputsBuilder.build(dom: page.dom)

        page.dom.setAttributes(["title": "x"], of: first)
        let changes: LayoutDomChanges = LayoutDomChanges.collect(dom: page.dom, previous: before)

        #expect(changes.nodes.map(\.id) == [first])
        #expect(changes.reusesPrevious)
    }

    @Test func layoutChangesAreTakenFromTheMarksOfThePass() {
        let page: DOMBuilder = DOMBuilder()
        let box: NodeID = page.element("div", ["class": "a"], in: page.dom.root)
        let made: StyleResult = result(page, ".a { width: 5px; }")
        let changes: LayoutDomChanges = LayoutDomChanges.collect(dom: page.dom, previous: nil)
        var columns: StyleColumns = StyleColumns(result: made, styles: page.dom.styleColumn)

        let inputs: LayoutInputs = LayoutInputsBuilder.apply(changes, previous: nil, styles: &columns)

        #expect(inputs.styleChanges(box).contains(.width))
        #expect(columns.marks[box.index].layoutChanges.isEmpty)
    }
}
