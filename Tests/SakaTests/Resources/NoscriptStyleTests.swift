import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct NoscriptStyleTests {
    // HTML §15.3.1 "hidden elements"
    @Test(arguments: ["", "noscript { display: block }", "noscript { display: block !important }"])
    func aNoscriptIsNeverShown(rules: String) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>shown</p><noscript>Enable JavaScript</noscript>", rules: "")
        page.frame.setStyleRules(defaultStyleSheet + CSSParser(rules).parse().rules)
        page.frame.setNeedsRender()
        page.frame.render()

        let noscript: ElementRef = try #require(page.firstElement(tag: "noscript"))
        let shown: ElementRef = try #require(page.firstElement(tag: "p"))
        #expect(noscript.style.computed.layout.display == .none)
        #expect(page.layoutID(of: noscript) == nil)
        #expect(page.layoutID(of: shown) != nil)
    }
}
