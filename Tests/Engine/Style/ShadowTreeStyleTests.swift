import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ShadowTreeStyleTests {
    private static let html: String = "<html><head><style id=sheet>\(pageRules)</style></head><body><div id=host class=card><p id=light>light</p></div><p id=outside>outside</p></body></html>"
    private static let pageRules: String = "p { color: red; } #inside { color: red; } .card p { color: red; } #host { width: 100px; }"

    // MARK: - Rules stay in their tree

    @Test func rulesDoNotCrossTheBorder() throws {
        let page: LayoutTestPage = Self.page(inside: "<style>p { color: green; } #outside { color: green; } .card { color: green; }</style><p id=inside>x</p>")
        #expect(try Self.color(of: "inside", in: page) == "green")
        #expect(try Self.color(of: "outside", in: page) == "red")
        #expect(try Self.color(of: "host", in: page) == "black")
    }

    @Test func thePageCannotStyleTheInside() throws {
        let page: LayoutTestPage = Self.page(inside: "<p id=inside>x</p>")
        #expect(try Self.color(of: "inside", in: page) == "black")
        page.frame.js.run(script: "change", code: "document.getElementById('sheet').textContent = 'p { color: blue; }'")
        page.frame.render()
        #expect(try Self.color(of: "inside", in: page) == "black")
        #expect(try Self.color(of: "outside", in: page) == "blue")
    }

    @Test func theBrowsersOwnRulesReachTheInside() throws {
        let page: LayoutTestPage = Self.page(inside: "<h1 id=inside>x</h1>", ownRules: "h1 { font-size: 32px; }")
        #expect(try Self.style(of: "inside", in: page).text.font.size == 32)
    }

    @Test func aStyleAddedOrRemovedLaterCounts() throws {
        let page: LayoutTestPage = Self.page(inside: "<p id=inside>x</p>")
        page.frame.js.run(script: "add", code: "var style = document.createElement('style'); style.textContent = 'p { color: green; }'; root.append(style)")
        page.frame.render()
        #expect(try Self.color(of: "inside", in: page) == "green")
        page.frame.js.run(script: "remove", code: "style.remove()")
        page.frame.render()
        #expect(try Self.color(of: "inside", in: page) == "black")
    }

    @Test func aHostPutInLaterBringsItsStyles() throws {
        let page: LayoutTestPage = Self.page(inside: "")
        page.frame.js.run(script: "add", code: """
            var other = document.createElement('div'), tree = other.attachShadow({ mode: 'closed' }); tree.innerHTML = '<style>p { color: green; }</style><p id=late>x</p>'; document.body.append(other);
        """)
        page.frame.render()
        #expect(try Self.color(of: "late", in: page) == "green")
        #expect(try Self.color(of: "outside", in: page) == "red")
    }

    // MARK: - :host

    @Test(arguments: [
        (":host { color: green; }", "green"), (":host(.card) { color: green; }", "green"), (":host(.other) { color: green; }", "black"), (":host(#host.card) { color: green; }", "green"),
        ("#host { color: green; }", "black"), ("* { color: green; }", "black"), (":host p { color: green; }", "black"), (":host.card { color: green; }", "black"), (":not(p) { color: green; }", "black"),
    ])
    func theInsideCanStyleItsHost(rule: String, expected: String) throws {
        let page: LayoutTestPage = Self.page(inside: "<style>\(rule)</style><b>x</b>")
        #expect(try Self.color(of: "host", in: page) == expected)
    }

    @Test(arguments: [(":host p { color: green; }", "green"), (":host(.card) p { color: green; }", "green"), (":host(.other) p { color: green; }", "black"), (":root p { color: green; }", "black"), ("body p { color: green; }", "black")])
    func theHostIsTheTopOfItsTree(rule: String, expected: String) throws {
        let page: LayoutTestPage = Self.page(inside: "<style>\(rule)</style><p id=inside>x</p>")
        #expect(try Self.color(of: "inside", in: page) == expected)
    }

    @Test func thePageWinsOverTheHostRuleExceptWhenImportant() throws {
        #expect(try Self.width(rule: ":host { width: 50px; }") == 100)
        #expect(try Self.width(rule: ":host { width: 50px !important; }") == 50)
    }

    @Test func aClassOnTheHostChangesTheInside() throws {
        let page: LayoutTestPage = Self.page(inside: "<style>:host(.on) p { color: green; }</style><p id=inside>x</p>")
        #expect(try Self.color(of: "inside", in: page) == "black")
        page.frame.js.run(script: "change", code: "host.setAttribute('class', 'on')")
        page.frame.render()
        #expect(try Self.color(of: "inside", in: page) == "green")
    }

    // MARK: - Hover and keyframes

    @Test(arguments: ["div:hover p { color: green; }", ":host(:hover) p { color: green; }", ":host(:hover) { color: green; }"])
    func hoverInsideStylesTheInside(rule: String) throws {
        let page: LayoutTestPage = Self.page(inside: "<style>\(rule)</style><div><b>point</b><p id=inside>x</p></div>")
        #expect(try Self.color(of: "inside", in: page) == "black")
        let point: Point = page.textPoint("point", offset: 1)
        page.tab.hover(x: point.x, y: point.y)
        page.frame.render()
        page.frame.render()
        #expect(try Self.color(of: "inside", in: page) == "green")
        page.tab.hover(x: 799, y: 599)
        page.frame.render()
        page.frame.render()
        #expect(try Self.color(of: "inside", in: page) == "black")
    }

    @Test func keyframesAreLookedForInTheirOwnTreeFirst() throws {
        let page: LayoutTestPage = Self.page(inside: """
            <style>@keyframes own { from { opacity: 0 } to { opacity: 1 } } p { animation: own 1s; }</style><p id=inside>x</p>
            """)
        #expect(try !Self.element("inside", in: page).ref.animations.isEmpty)
        page.frame.js.run(script: "change", code: "document.getElementById('outside').style = 'animation: own 1s'")
        page.frame.render()
        #expect(try Self.element("outside", in: page).ref.animations.isEmpty)
    }

    // MARK: - Media and :has()

    @Test func mediaRulesInsideFollowTheWindow() throws {
        let page: LayoutTestPage = Self.page(inside: "<style>@media (max-width: 500px) { p { color: green; } :host { color: blue; } }</style><p id=inside>x</p>")
        #expect(try Self.color(of: "inside", in: page) == "black")
        page.tab.resize(width: 400, height: 600)
        page.frame.render()
        #expect(try Self.color(of: "inside", in: page) == "green")
        #expect(try Self.color(of: "host", in: page) == "blue")
        #expect(try Self.color(of: "outside", in: page) == "red")
    }

    @Test func hasLooksOnlyInsideItsOwnTree() throws {
        let page: LayoutTestPage = Self.page(inside: "<style>div:has(b) { color: green; }</style><div id=inside><b>x</b></div>", ownRules: "div:has(b) { height: 77px; }")
        #expect(try Self.color(of: "inside", in: page) == "green")
        #expect(try Self.color(of: "host", in: page) == "black")
        #expect(try Self.style(of: "host", in: page).box.size.height != .px(77))
    }

    // MARK: - Helpers

    private static func width(rule: String) throws -> CGFloat {
        let page: LayoutTestPage = page(inside: "<style>\(rule)</style>x")
        let host: ElementRef = try element("host", in: page)
        return page.tree.width(try #require(page.firstBlockID(in: host)))
    }

    private static func page(inside: String, ownRules: String = "") -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: "var host = document.getElementById('host'), root = host.attachShadow({ mode: 'open' });")
        page.frame.reloadStylesheets()
        page.frame.appendStyleRules(CSSParser(ownRules, origin: .userAgent).parse().rules)
        page.frame.js.run(script: "fill", code: "root.innerHTML = `\(inside)`")
        if !ownRules.isEmpty { page.frame.appendStyleRules(CSSParser(ownRules, origin: .userAgent).parse().rules) }
        page.frame.setNeedsRender()
        page.frame.render()
        return page
    }

    private static func element(_ id: String, in page: LayoutTestPage) throws -> ElementRef {
        return try #require(shadowIncludingTree(page.frame.nodes).compactMap({ $0.element }).first(where: { $0.attributes["id"] == id }))
    }

    private static func style(of id: String, in page: LayoutTestPage) throws -> ComputedStyle {
        return try element(id, in: page).style.computed
    }

    private static func color(of id: String, in page: LayoutTestPage) throws -> String {
        let color: BrowserColor = try style(of: id, in: page).text.color
        return try #require(["black", "red", "green", "blue"].first(where: { BrowserColor(cssName: $0) == color }))
    }
}
