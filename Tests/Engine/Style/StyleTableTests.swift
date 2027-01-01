import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StyleTableTests {
    private static let rules: String = "body, li { display: block; } li { color: red; margin-top: 2px; } .big { font-size: 30px; }"

    // MARK: - Sharing

    @Test func nodesThatLookTheSameShareOneStyle() throws {
        let page: LayoutTestPage = list(count: 20)
        let items: [ElementRef] = rows(page)
        let texts: [DOMRef] = items.compactMap({ $0.children.first })

        #expect(Set(items.map({ ObjectIdentifier($0.style.shared) })).count == 1)
        #expect(Set(texts.map({ ObjectIdentifier($0.style.shared) })).count == 1)
        #expect(items[0].style.shared !== texts[0].style.shared)
        let input: LayoutInput = try #require(page.tree.inputs.input(items[3].id))
        #expect(input.style.shared === items[3].style.shared)
    }

    @Test func aNodeThatStopsLookingDifferentSharesAgain() {
        let page: LayoutTestPage = list(count: 3)
        let items: [ElementRef] = rows(page)
        restyle(page, items[1], className: "big")
        #expect(items[1].style.shared !== items[0].style.shared)
        #expect(items[1].style.computed.text.font.size == 30)

        restyle(page, items[1], className: "")
        #expect(items[1].style.shared === items[0].style.shared)
        expectIncrementalMatchesFull(page)
    }

    // MARK: - Changing one node

    @Test func changingOneNodeLeavesTheOthersAlone() {
        let page: LayoutTestPage = list(count: 3)
        let items: [ElementRef] = rows(page)
        items[0].dom.mutateStyle(of: items[0].id, { $0.text.color = BrowserColor(cssName: "blue") })
        items[1].dom.set(.number(0.5), for: .opacity, of: items[1].id)

        #expect(items[0].style.computed.text.color == BrowserColor(cssName: "blue"))
        #expect(items[1].style.computed.visual.effects.opacity == 0.5)
        #expect(items[2].style.computed.text.color == BrowserColor(cssName: "red"))
        #expect(items[2].style.computed.visual.effects.opacity == 1)
    }

    @Test func animatingDoesNotFillTheTable() {
        let page: LayoutTestPage = list(count: 1)
        var fields: StyleFields = rows(page)[0].style
        var marks: StyleMarks = StyleMarks()
        let before: Int = page.tab.styleTable.count
        #expect(before > 0)
        for step in 0..<500 { fields.set(.number(Double(step) / 1000), for: .opacity, marks: &marks) }
        #expect(fields.computed.visual.effects.opacity == 0.499)
        #expect(page.tab.styleTable.count == before)
    }

    @Test func applyingTheSameDeclarationsIsNotAChange() {
        var fields: StyleFields = StyleFields()
        var marks: StyleMarks = StyleMarks()
        fields.apply(["width": "10px"], marks: &marks)
        _ = marks.takeLayoutChanges()
        let revision: UInt64 = fields.revision
        fields.apply(["width": "10px"], marks: &marks)
        #expect(fields.revision == revision && !marks.hasLayoutChanges)
        fields.apply(["width": "11px"], marks: &marks)
        #expect(fields.revision > revision && marks.takeLayoutChanges() == [.width])
    }

    // MARK: - The table

    @Test func equalStylesGiveTheSameObject() {
        let table: StyleTable = StyleTable()
        let first: SharedStyle = table.share(style(width: 1))
        #expect(table.share(style(width: 1)) === first)
        #expect(table.share(style(width: 2)) !== first)
        #expect(table.share(style(width: 2)).value == style(width: 2))
        #expect(table.count == 2)
    }

    @Test func differentStylesWithTheSameHashAreEachShared() {
        let table: StyleTable = StyleTable()
        var other: ComputedStyle = style(width: 1)
        other.layout.zIndex = 7
        #expect(other.hashValue == style(width: 1).hashValue)
        let first: SharedStyle = table.share(style(width: 1))
        let second: SharedStyle = table.share(other)
        #expect(second.value.layout.zIndex == 7 && first.value.layout.zIndex != 7)
        #expect(table.share(other) === second && table.share(style(width: 1)) === first)
        #expect(table.count == 2)
    }

    @Test func stylesNobodyUsesAreDropped() {
        let table: StyleTable = StyleTable()
        let kept: [SharedStyle] = (0..<10).map({ table.share(style(width: CGFloat($0))) })
        for width in 10..<5000 { _ = table.share(style(width: CGFloat(width))) }
        #expect(table.count < 600)
        for (width, shared) in kept.enumerated() { #expect(table.share(style(width: CGFloat(width))) === shared) }
    }

    @Test func aStyleThatIsNotEqualToItselfIsStillUsable() {
        let table: StyleTable = StyleTable()
        for _ in 0..<2000 { #expect(table.share(style(width: .nan)).value.box.size.width?.px.isNaN == true) }
        #expect(table.count < 600)
    }

    // MARK: - Helpers

    private func style(width: CGFloat) -> ComputedStyle {
        var style: ComputedStyle = .initial
        style.box.size.width = .px(width)
        return style
    }

    private func list(count: Int) -> LayoutTestPage {
        return LayoutTestPage(html: String(repeating: "<li>row</li>", count: count), rules: Self.rules)
    }

    private func rows(_ page: LayoutTestPage) -> [ElementRef] {
        return treeToList(page.frame.nodes).compactMap({ $0.element }).filter({ $0.tag == "li" })
    }

    private func restyle(_ page: LayoutTestPage, _ element: ElementRef, className: String) {
        page.frame.dom.setAttribute("class", className, of: element.id)
        page.frame.setNeedsStyleSubtree(element.ref)
        page.frame.render()
    }
}
