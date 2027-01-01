import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StyleCacheTests {
    // MARK: - Oracle

    @Test(arguments: 0..<4)
    func aPageLooksTheSameWithoutTheCache(seed: Int) {
        StyleCachePage.expectRandomPageLooksTheSameWithoutTheCache(seed: seed)
    }

    // MARK: - What is shared

    @Test func childrenThatMatchTheSameRulesAreResolvedOnce() {
        let page: DOMBuilder = DOMBuilder()
        for _ in 0..<50 { page.text("x", in: page.element("p", ["class": "a"], in: page.dom.root)) }
        profiler.reset()
        StyleCachePage.style(page.dom, StyleCachePage.index(StyleCache.defaultLimit))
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
        let index: RuleIndex = StyleCachePage.index(StyleCache.defaultLimit)
        StyleCachePage.style(page.dom, index)
        #expect(index.styles.count == 0)
    }

    @Test func shadowHostsAndTheirContentsAreNotStored() throws {
        let page: DOMBuilder = DOMBuilder()
        let host: NodeID = page.element("div", in: page.dom.root)
        page.element("p", in: try #require(page.dom.attachShadow(to: host, mode: .open)))
        let index: RuleIndex = StyleCachePage.index(StyleCache.defaultLimit)
        StyleCachePage.style(page.dom, index)
        #expect(index.styles.count <= 1)
    }

    @Test func forcedColorsAreNotStored() {
        let page: DOMBuilder = DOMBuilder()
        page.element("p", in: page.dom.root)
        let index: RuleIndex = StyleCachePage.index(StyleCache.defaultLimit)
        StyleCachePage.style(page.dom, index, width: 800, forcedColors: true)
        #expect(index.styles.count == 0)
    }

    @Test func theCacheStaysWithinItsLimit() {
        let page: DOMBuilder = DOMBuilder()
        var parent: NodeID = page.dom.root
        for level in 0..<40 { parent = page.element("div", ["class": level % 2 == 0 ? "a" : "flex"], in: parent) }
        let index: RuleIndex = StyleCachePage.index(8)
        StyleCachePage.style(page.dom, index)
        #expect(index.styles.count <= 8 && index.styles.count > 0)
    }
}
