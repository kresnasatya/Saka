import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FlexStyleTests {
    // MARK: - Longhands

    // CSS Flexbox 1 §5 and §7.2, CSS Box Alignment 3 §5, CSS Display 3 §2
    @Test(arguments: [
        ("", "flex-direction", "row"), ("", "flex-wrap", "nowrap"), ("", "flex-grow", "0"), ("", "flex-shrink", "1"), ("", "flex-basis", "auto"), ("", "order", "0"), ("", "justify-content", "normal"), ("", "align-content", "normal"),
        ("flex-direction: COLUMN", "flex-direction", "column"), ("flex-direction: row-reverse", "flex-direction", "row-reverse"), ("flex-direction: column-reverse", "flex-direction", "column-reverse"),
        ("flex-wrap: wrap", "flex-wrap", "wrap"), ("flex-wrap: wrap-reverse", "flex-wrap", "wrap-reverse"), ("flex-grow: 1.5", "flex-grow", "1.5"), ("flex-grow: 1e2", "flex-grow", "100"), ("flex-shrink: 0", "flex-shrink", "0"), ("flex-shrink: .5", "flex-shrink", "0.5"),
        ("flex-basis: 10px", "flex-basis", "10px"), ("flex-basis: 50%", "flex-basis", "50%"), ("flex-basis: calc(50% - 10px)", "flex-basis", "calc(50% - 10px)"), ("flex-basis: content", "flex-basis", "content"), ("flex-basis: 0", "flex-basis", "0px"), ("font-size: 10px; flex-basis: 2em", "flex-basis", "20px"),
        ("order: -3", "order", "-3"), ("order: +2", "order", "2"), ("order: 99999999999999999999", "order", "2147483647"), ("order: -99999999999999999999", "order", "-2147483648"),
        ("justify-content: space-between", "justify-content", "space-between"), ("justify-content: left", "justify-content", "left"), ("justify-content: flex-end", "justify-content", "flex-end"), ("justify-content: space-evenly", "justify-content", "space-evenly"),
        ("align-content: space-around", "align-content", "space-around"), ("align-content: stretch", "align-content", "stretch"), ("display: flex", "display", "flex"), ("display: inline-flex", "display", "inline-flex"), ("display: flex; float: left", "display", "flex"), ("display: inline-flex; position: absolute", "display", "flex"),
    ])
    func valuesAreReadAndGivenBack(css: String, name: String, expected: String) {
        #expect(Self.computed(css, name) == expected)
    }

    @Test(arguments: [
        ("flex-direction: column; flex-direction: nonsense", "flex-direction", "column"), ("flex-direction: column; flex-direction: row column", "flex-direction", "column"), ("flex-wrap: wrap; flex-wrap: nonsense", "flex-wrap", "wrap"),
        ("flex-grow: 2; flex-grow: -1", "flex-grow", "2"), ("flex-grow: 2; flex-grow: 1px", "flex-grow", "2"), ("flex-grow: 2; flex-grow: inf", "flex-grow", "2"), ("flex-grow: 2; flex-grow: nan", "flex-grow", "2"), ("flex-grow: 2; flex-grow: 0x10", "flex-grow", "2"), ("flex-grow: 2; flex-grow: 1 2", "flex-grow", "2"), ("flex-shrink: 2; flex-shrink: auto", "flex-shrink", "2"),
        ("flex-basis: 5px; flex-basis: -1px", "flex-basis", "5px"), ("flex-basis: 5px; flex-basis: 5", "flex-basis", "5px"), ("flex-basis: 5px; flex-basis: min-content", "flex-basis", "5px"), ("order: 1; order: 1.5", "order", "1"), ("order: 1; order: auto", "order", "1"),
        ("justify-content: end; justify-content: nonsense", "justify-content", "end"), ("justify-content: end; justify-content: baseline", "justify-content", "end"), ("justify-content: end; justify-content: self-end", "justify-content", "end"), ("justify-content: end; justify-content: center center", "justify-content", "end"), ("align-content: end; align-content: left", "align-content", "end"),
    ])
    func aWrongValueIsDropped(css: String, name: String, expected: String) {
        #expect(Self.computed(css, name) == expected)
    }

    @Test(arguments: ["flex: 1 1 calc(", "flex-grow: calc(1", "flex-grow: 1)", "flex-basis: calc(1px"])
    func aMissingBracketIsAWrongValue(css: String) {
        let style: InlineStyle = InlineStyle("flex: 2 3 4px; \(css)")
        #expect(["flex-grow", "flex-shrink", "flex-basis"].map({ style.value($0) }) == ["2", "3", "4px"])
    }

    // MARK: - Shorthands

    // CSS Flexbox 1 §7.1
    @Test(arguments: [
        ("flex: none", "0 0 auto"), ("flex: auto", "1 1 auto"), ("flex: initial", "0 1 auto"), ("flex: 1", "1 1 0px"), ("flex: 0", "0 1 0px"), ("flex: 2 3", "2 3 0px"), ("flex: 10px", "1 1 10px"), ("flex: 2 10px", "2 1 10px"), ("flex: 10px 2", "2 1 10px"), ("flex: 10px 2 3", "2 3 10px"),
        ("flex: 0 0 0", "0 0 0px"), ("flex: 0 0", "0 0 0px"), ("flex: 0 0px", "0 1 0px"), ("flex: 1 1 content", "1 1 content"), ("flex: 1 1 50%", "1 1 50%"), ("flex: 1 1 calc(100% - 5px)", "1 1 calc(100% - 5px)"), ("flex: 1; flex-basis: 5px", "1 1 5px"), ("flex-basis: 5px; flex: 1", "1 1 0px"), ("flex: 1 /* a */ 1 auto", "1 1 auto"),
        ("flex: 2; flex: -1", "2 1 0px"), ("flex: 2; flex: 1 2 3 4", "2 1 0px"), ("flex: 2; flex: 1 2 3", "2 1 0px"), ("flex: 2; flex: 1 auto 1", "2 1 0px"), ("flex: 2; flex: none 1", "2 1 0px"), ("flex: 2; flex: auto auto", "2 1 0px"), ("flex: 2; flex: 1 2 -3px", "2 1 0px"), ("flex: 2; flex: ", "2 1 0px"),
        ("flex: 2; flex: unset", "0 1 auto"), ("--f: 3 3 7px; flex: var(--f)", "3 3 7px"), ("--f: 5; flex-grow: var(--f)", "5 1 auto"),
    ])
    func flexSetsItsThreeParts(css: String, expected: String) {
        #expect(Self.computed(css, "flex") == expected)
    }

    // CSS Flexbox 1 §5.3 and CSS Box Alignment 3 §5.2
    @Test(arguments: [
        ("flex-flow: column wrap", "flex-direction", "column"), ("flex-flow: column wrap", "flex-wrap", "wrap"), ("flex-flow: wrap column", "flex-direction", "column"), ("flex-direction: column; flex-flow: wrap", "flex-direction", "row"), ("flex-flow: column", "flex-wrap", "nowrap"), ("flex-flow: wrap; flex-flow: wrap wrap", "flex-wrap", "wrap"),
        ("flex-flow: wrap; flex-flow: nonsense", "flex-wrap", "wrap"), ("flex-flow: column wrap", "flex-flow", "column wrap"), ("flex-flow: wrap", "flex-flow", "wrap"), ("flex-flow: column", "flex-flow", "column"), ("", "flex-flow", "row"),
        ("place-content: center", "justify-content", "center"), ("place-content: center", "align-content", "center"), ("place-content: start end", "place-content", "start end"), ("place-content: center; place-content: left", "align-content", "center"), ("place-content: start left", "justify-content", "left"), ("place-content: end; place-content: center left right", "align-content", "end"),
    ])
    func flowAndPlacementSetTheirParts(css: String, name: String, expected: String) {
        #expect(Self.computed(css, name) == expected)
    }

    @Test func aChildCanInheritTheValues() {
        let page: LayoutTestPage = Self.page("<div id=\"p\"><i id=\"x\"></i></div>", rules: "#p { flex: 2 3 4px; order: 5; justify-content: center } #x { flex: inherit; order: inherit }")
        #expect(page.frame.js.evaluate("var c = getComputedStyle(document.getElementById('x')); [c.flex, c.order, c.justifyContent].join()") == "2 3 4px,5,normal")
    }

    @Test func scriptsSetAndRemoveTheValues() {
        let page: LayoutTestPage = Self.page("<i id=\"x\"></i>", rules: "")
        #expect(page.frame.js.evaluate("""
            var s = document.getElementById('x').style; s.flex = '1 2 3px'; s.flexDirection = 'column'; s.flexDirection = 'nonsense'; s.justifyContent = 'center'; s.order = 4;
            var all = [s.flexGrow, s.flexShrink, s.flexBasis, s.flex, s.flexDirection, s.justifyContent, s.order, 'alignContent' in s, 'flexFlow' in s]; s.flex = ''; all.concat([s.flexGrow === '', s.flex === '']).join()
        """) == "1,2,3px,1 2 3px,column,center,4,true,true,true,true")
    }

    // MARK: - What does not change yet

    // CSS Conditional 3 §6.1
    @Test(arguments: ["(display: flex)", "(flex: 1)", "(flex-direction: column)", "(justify-content: center)", "(order: 1)", "(place-content: center)"])
    func supportIsNotClaimedYet(condition: String) {
        #expect(CSSParser("@supports \(condition) { p { color: red } }").parse().rules.isEmpty)
    }

    @Test func aFlexBoxIsStillLaidOutAsABlock() throws {
        let html: String = "<div id=\"x\"><div>a</div><div>b</div><span>c</span><span>d</span></div>"
        let block: LayoutTestPage = Self.page(html, rules: "div { display: block }")
        let flex: LayoutTestPage = Self.page(html, rules: "div { display: block } #x { display: flex; flex-flow: column wrap; justify-content: center; align-content: end } #x > * { flex: 1; order: 1 }")
        let boxes: String = "Array.from(document.querySelectorAll('div, span'), function (e) { var r = e.getBoundingClientRect(); return [r.x, r.y, r.width, r.height].join(' '); }).join()"
        let found: String = try #require(flex.frame.js.evaluate(boxes))
        #expect(found == block.frame.js.evaluate(boxes))
        #expect(found.split(separator: ",").count == 5)
    }

    @Test func onlyBoxesThatUseTheValuesCarryThem() throws {
        let page: LayoutTestPage = Self.page("<i id=\"x\"></i><b id=\"y\"></b>", rules: "#x { flex: 1 } #y { flex: 0 1 auto; order: 0 }")
        #expect(try #require(page.firstElement(id: "x")).style.computed.layout.items != .initial)
        #expect(try #require(page.firstElement(id: "y")).style.computed.layout.arrangement.sharesItems(with: LayoutStyle.initial.arrangement))
    }

    @Test(arguments: ["flex-direction: column", "flex-wrap: wrap", "flex-grow: 1", "flex-shrink: 2", "flex-basis: 1px", "order: 1", "justify-content: end", "align-content: end"])
    func eachChangeIsNoticed(css: String) throws {
        let page: LayoutTestPage = Self.page("<i id=\"x\"></i><i id=\"y\"></i>", rules: "#x { \(css) }")
        let changed: ComputedStyle = try #require(page.firstElement(id: "x")).style.computed
        let plain: ComputedStyle = try #require(page.firstElement(id: "y")).style.computed
        #expect(changed.changed(from: plain).map(\.cssName) == [String(css.prefix(while: { $0 != ":" }))])
    }

    // MARK: - Helpers

    private static func page(_ html: String, rules: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<html><body>\(html)</body></html>", rules: "html, body { display: block } \(rules)")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }

    private static func computed(_ css: String, _ name: String) -> String? {
        let page: LayoutTestPage = page("<i id=\"x\"></i>", rules: "#x { \(css) }")
        return withExtendedLifetime(page, { page.frame.js.evaluate("getComputedStyle(document.getElementById('x')).getPropertyValue('\(name)')") })
    }
}
