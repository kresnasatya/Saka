import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StyleCacheTests {
    nonisolated private static let rules: String = """
        :root { --c: green; font-size: 20px; }
        div, p, ul, li, section { display: block; }
        .a { color: red; margin-top: 1em; } .b { width: 50vw; padding: 1rem; float: left; }
        .flex { display: flex; font-size: 1.2em; } .grid { display: grid; } .var { color: var(--c); } .set { --c: navy; }
        .take { background-color: inherit; } .plain { color: initial; } .odd { mystery: 1; animation: x 1s; }
        .a > .b { opacity: 0.5; } .a + span { font-weight: bold; } .abs { position: absolute; }
        @media (max-width: 500px) { .a { color: blue; } }
        """

    // MARK: - Oracle

    @Test(arguments: 0..<40)
    func aPageLooksTheSameWithoutTheCache(seed: Int) {
        let cached: DOMTree = Self.randomPage(seed)
        let plain: DOMTree = Self.randomPage(seed)
        let withCache: RuleIndex = Self.index(StyleCache.defaultLimit)
        let without: RuleIndex = Self.index(0)
        var random: SeededRandom = SeededRandom(seed: UInt64(seed) &+ 1000)

        for step in 0..<6 {
            let width: CGFloat = step == 3 ? 400 : 800
            let forced: Bool = step == 5
            Self.style(cached, withCache, width: width, forcedColors: forced)
            Self.style(plain, without, width: width, forcedColors: forced)
            Self.expectSame(cached, plain, "seed \(seed), step \(step)")

            let target: NodeID = NodeID(index: random.next(below: cached.nodeCount))
            let change: [String: String] = Self.randomAttributes(&random)
            for dom: DOMTree in [cached, plain] where dom.isElement(target) {
                dom.setAttributes(change, of: target)
                StyleInvalidation.markDocument(dom.ref(dom.root))
            }
        }
        #expect(without.styles.count == 0)
    }

    // MARK: - What is shared

    @Test func childrenThatMatchTheSameRulesAreResolvedOnce() {
        let page: DOMBuilder = DOMBuilder()
        for _ in 0..<50 { page.text("x", in: page.element("p", ["class": "a"], in: page.dom.root)) }
        profiler.reset()
        Self.style(page.dom, Self.index(StyleCache.defaultLimit))
        #expect(profiler.snapshot()["style.cache.store"]?.count == 2)
        #expect(profiler.snapshot()["style.cache.hit"]?.count == 98)
    }

    @Test(arguments: [
        ("p", ["style": "color: red"]), ("p", ["dir": "rtl"]), ("p", ["align": "center"]), ("bdi", [:]), ("br", [:]), ("ul", [:]), ("li", [:]),
        ("table", [:]), ("td", [:]), ("th", [:]), ("textarea", [:]), ("img", ["width": "4"]), ("p", ["class": "var"]), ("p", ["class": "set"]),
    ])
    func whatDependsOnMoreIsNotStored(tag: String, attributes: [String: String]) {
        let page: DOMBuilder = DOMBuilder()
        page.element(tag, attributes, in: page.dom.root)
        let index: RuleIndex = Self.index(StyleCache.defaultLimit)
        Self.style(page.dom, index)
        #expect(index.styles.count == 0)
    }

    @Test func shadowHostsAndTheirContentsAreNotStored() throws {
        let page: DOMBuilder = DOMBuilder()
        let host: NodeID = page.element("div", in: page.dom.root)
        page.element("p", in: try #require(page.dom.attachShadow(to: host, mode: .open)))
        let index: RuleIndex = Self.index(StyleCache.defaultLimit)
        Self.style(page.dom, index)
        #expect(index.styles.count <= 1)
    }

    @Test func forcedColorsAreNotStored() {
        let page: DOMBuilder = DOMBuilder()
        page.element("p", in: page.dom.root)
        let index: RuleIndex = Self.index(StyleCache.defaultLimit)
        Self.style(page.dom, index, width: 800, forcedColors: true)
        #expect(index.styles.count == 0)
    }

    @Test func theCacheStaysWithinItsLimit() {
        let page: DOMBuilder = DOMBuilder()
        var parent: NodeID = page.dom.root
        for level in 0..<40 { parent = page.element("div", ["class": level % 2 == 0 ? "a" : "flex"], in: parent) }
        let index: RuleIndex = Self.index(8)
        Self.style(page.dom, index)
        #expect(index.styles.count <= 8 && index.styles.count > 0)
    }

    // MARK: - Helpers

    private static func index(_ limit: Int) -> RuleIndex {
        return RuleIndex(rules: CascadeOrder.sorted(CSSParser(rules).parse().rules), cachedStyles: limit)
    }

    private static func style(_ dom: DOMTree, _ index: RuleIndex, width: CGFloat = 800, forcedColors: Bool = false) {
        let media: MediaFeatures = MediaFeatures(
            preferences: ColorPreferences(prefersDark: false, usesForcedColors: forcedColors),
            viewport: Size(width: width, height: 600),
            resolution: 1
        )
        let rules: TreeRules = TreeRules(document: index, userAgent: RuleIndex(rules: []), shadows: [:])
        StyleInvalidation.markDocument(dom.ref(dom.root))
        applyStyle(node: dom.ref(dom.root), cascade: StyleCascade(rules: rules, media: media, scope: nil))
    }

    private static func expectSame(_ first: DOMTree, _ second: DOMTree, _ place: String) {
        for (a, b): (DOMRef, DOMRef) in zip(shadowIncludingTree(first.ref(first.root)), shadowIncludingTree(second.ref(second.root))) {
            let label: String = "\(place), node \(a.id.raw) \(a.element?.tag ?? "text")"
            #expect(a.style.computed == b.style.computed, "\(label)")
            #expect(a.style.unknown == b.style.unknown, "\(label)")
            #expect(a.style.dependencies == b.style.dependencies, "\(label)")
            #expect(a.style.customProperties == b.style.customProperties, "\(label)")
            #expect(a.style.hasLayoutChanges == b.style.hasLayoutChanges, "\(label)")
            #expect(a.style.resolved.inherited.canReapply == b.style.resolved.inherited.canReapply, "\(label)")
            #expect(a.style.resolved.inherited.declarations == b.style.resolved.inherited.declarations, "\(label)")
        }
    }

    private static func randomPage(_ seed: Int) -> DOMTree {
        let page: DOMBuilder = DOMBuilder()
        var random: SeededRandom = SeededRandom(seed: UInt64(seed))
        let tags: [String] = ["div", "div", "p", "span", "section", "ul", "li", "table", "tr", "td", "th", "br", "bdi", "img", "textarea"]
        var parents: [NodeID] = [page.dom.root]
        for _ in 0..<60 {
            let parent: NodeID = parents[random.next(below: parents.count)]
            let tag: String = tags[random.next(below: tags.count)]
            let node: NodeID = page.element(tag, randomAttributes(&random), in: parent)
            if tag != "br", tag != "img" { parents.append(node) }
            if random.next(below: 3) == 0 { page.text("word", in: node) }
            if random.next(below: 12) == 0, let shadow: NodeID = page.dom.attachShadow(to: node, mode: .open) { parents.append(shadow) }
        }
        return page.dom
    }

    private static func randomAttributes(_ random: inout SeededRandom) -> [String: String] {
        let classes: [String] = ["a", "b", "flex", "grid", "var", "set", "take", "plain", "odd", "abs"]
        var attributes: [String: String] = [:]
        attributes["class"] = (0..<random.next(below: 3)).map({ _ in classes[random.next(below: classes.count)] }).joined(separator: " ")
        if random.next(below: 10) == 0 { attributes["style"] = "color: teal; font-size: 2em" }
        if random.next(below: 12) == 0 { attributes["dir"] = "rtl" }
        if random.next(below: 12) == 0 { attributes["align"] = "center" }
        return attributes
    }
}

// MARK: - SeededRandom

private struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed &* 0x9E37_79B9_7F4A_7C15 | 1
    }

    mutating func next(below limit: Int) -> Int {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Int(state >> 33) % limit
    }
}
