import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScrollIntoViewTests {
    private static let style: String = "<style>body { margin: 0 } div { display: block } #a, #c { height: 2000px } #b { height: 100px }</style>"
    private static let tall: String = style + "<div id=a></div><div id=b></div><div id=c></div>"
    private static let helpers: String = "function $(id) { return document.getElementById(id); } function topOf(id) { return Math.round($(id).getBoundingClientRect().top); } function go(id, arg) { $(id).scrollIntoView(arg); return topOf(id); }"

    // MARK: - The page

    // CSSOM View §6.1
    @Test(arguments: [
        ("undefined", "0"), ("true", "0"), ("null", "0"), ("{}", "0"), ("false", "500"), ("{ block: 'start' }", "0"), ("{ block: 'center' }", "250"), ("{ block: 'end' }", "500"),
        ("{ block: 'nearest' }", "500"), ("{ block: 'end', inline: 'center', behavior: 'instant', container: 'nearest' }", "500"),
    ])
    func theElementGoesWhereItIsAskedTo(argument: String, expected: String) async throws {
        try await open(Self.tall) { js in
            #expect(js.evaluate("String(innerHeight - 100 - 500 + go('b', \(argument)))") == expected)
        }
    }

    @Test func nearestMovesOnlyAsFarAsNeeded() async throws {
        try await open(Self.tall) { js in
            #expect(js.evaluate("$('b').scrollIntoView(); var before = scrollY; $('b').scrollIntoView({ block: 'nearest' }); var same = scrollY === before; $('c').scrollIntoView(); [same, go('b', { block: 'nearest' })].join()") == "true,0")
        }
    }

    @Test func thePageDoesNotScrollPastItsEnds() async throws {
        try await open(Self.style + "<div id=first style='height: 10px'></div><div id=a></div><div id=last style='height: 10px'></div>") { js in
            #expect(js.evaluate("go('last') > 500 && topOf('last') < innerHeight") == true)
            #expect(js.evaluate("$('first').scrollIntoView(false); String(scrollY)") == "0")
        }
    }

    @Test(arguments: ["{ block: 'middle' }", "{ inline: 'x' }", "{ behavior: 'slow' }", "{ container: 'x' }"])
    func anUnknownWordIsRefused(argument: String) async throws {
        try await open(Self.tall) { js in
            #expect(js.evaluate("var name = 'none'; try { $('b').scrollIntoView(\(argument)); } catch (error) { name = error.name; } [name, scrollY].join()") == "TypeError,0")
        }
    }

    @Test(arguments: ["document.createElement('div')", "$('hidden')"])
    func whatIsNotShownMovesNothing(element: String) async throws {
        try await open(Self.tall + "<div id=hidden style='display: none'></div>") { js in
            #expect(js.evaluate("\(element).scrollIntoView(); String(scrollY)") == "0")
        }
    }

    @Test func smoothScrollingGetsThereOverSeveralFrames() async throws {
        try await ScriptedSite(files: ["/": Self.document(Self.tall)]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "helpers", code: Self.helpers)
            #expect(js.evaluate("$('b').scrollIntoView({ behavior: 'smooth' }); scrollY < 2000") == true)
            #expect(await ScriptedSite.wait({
                tab.runAnimationFrame()
                return js.evaluate("topOf('b')") == 0
            }))
        }
    }

    @Test func aTabInTheBackgroundLeavesTheShownOneAlone() async throws {
        try await ScriptedSite(files: ["/": Self.document(Self.tall)]).open { tab in
            let browser: Browser = try #require(tab.browser)
            tab.rootFrame.js.run(script: "helpers", code: Self.helpers)
            browser.newTab(tab.url)
            let shown: CGFloat = browser.activeTabScroll
            #expect(tab.rootFrame.js.evaluate("go('b')") == 0)
            #expect(browser.activeTabScroll == shown)
        }
    }

    // MARK: - Boxes that scroll

    private static let box: String = style + "<div id=before style='height: 1000px'></div><div id=box style='height: 200px; overflow: scroll'><div id=a></div><div id=b></div><div id=c></div></div><div id=after style='height: 2000px'></div>"

    @Test func theBoxAroundItScrollsTooAndThenThePage() async throws {
        try await open(Self.box) { js in
            #expect(js.evaluate("[go('b'), topOf('box')].join()") == "0,0")
            #expect(js.evaluate("[go('b', { block: 'end' }) - topOf('box'), innerHeight - topOf('box')].join()") == "100,200")
        }
    }

    @Test func onlyTheNearestBoxScrollsWhenAsked() async throws {
        try await open(Self.box) { js in
            #expect(js.evaluate("$('b').scrollIntoView({ container: 'nearest' }); [scrollY, topOf('b') - topOf('box')].join()") == "0,0")
        }
    }

    // MARK: - Frames

    @Test(arguments: [("/inner", "0,true"), ("https://other-site.example/inner", "0,false")])
    func thePageAroundAFrameOfTheSameOriginScrollsToo(source: String, expected: String) async throws {
        let page: String = Self.style + "<div id=a></div><iframe id=f src='\(source)' width=300 height=200></iframe><div id=c></div>"
        try await ScriptedSite(files: ["/": Self.document(page), "/inner": Self.document(Self.tall)]).open { tab in
            try #require(await ScriptedSite.wait({ tab.allFrames.count == 2 && !tab.isLoading && tab.allFrames.allSatisfy({ $0.loaded }) }))
            let child: Frame = try #require(tab.allFrames.first(where: { $0 !== tab.rootFrame }))
            child.js.run(script: "helpers", code: Self.helpers)
            let inside: Int? = child.js.evaluate("go('b')")
            let moved: Bool? = tab.rootFrame.js.evaluate("scrollY > 1000")
            #expect("\(inside ?? -1),\(moved ?? false)" == expected)
        }
    }

    private static func document(_ body: String) -> String {
        return "<!DOCTYPE html><html><head></head><body>\(body)</body></html>"
    }

    private func open(_ body: String, _ check: (JSRuntime) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": Self.document(body)]).open { tab in
            tab.rootFrame.js.run(script: "helpers", code: Self.helpers)
            try await check(tab.rootFrame.js)
        }
    }
}
