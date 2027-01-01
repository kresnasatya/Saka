import Foundation
import Testing

@testable import Engine
@testable import RealPlatformSupport
@testable import TestSupport

@Suite struct SVGStylesheetTests {
    static let red: BrowserColor = SVGTestPixels.red
    static let blue: BrowserColor = SVGTestPixels.blue
    static let square: String = #"d="M0 0h40v40H0z""#

    @Test(arguments: [
        ".a{fill:#f00}", " .a { fill : red ; } ", "path{fill:red}", "#p{fill:red}", "g .a{fill:red}", "g path.a{fill:red}", "*{fill:red}",
        ".z,.a{fill:red}", ".a{fill:blue}.a{fill:red}", ".a{fill:red}path{fill:blue}", "#p{fill:red}.a{fill:blue}", "path:not(.z){fill:red}",
        "/* note */.a{fill:red}", "<![CDATA[ .a{fill:red} ]]>", "<!-- x -->.a{fill:red}", "g &gt; .z{fill:blue}.a{fill:red}",
        "@media print{.a{fill:blue}}.a{fill:red}", "@import 'x.css';.a{fill:red}", ".a{fill:blue}.a{fill:red!important}",
    ])
    func rulesPaintShapes(css: String) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("<style>\(css)</style><g><path id=\"p\" class=\"a\" \(Self.square)/></g>")

        #expect(pixels.matches(Self.red, x: 20, y: 20))
    }

    // SVG 2 §6.6: a presentation attribute loses to every style rule, and the style attribute beats both.
    @Test func attributesLoseToRulesAndRulesToTheStyleAttribute() throws {
        let rule: String = "<style>path{fill:red}</style>"

        #expect(try SVGTestPixels.draw("\(rule)<path fill=\"blue\" \(Self.square)/>").matches(Self.red, x: 20, y: 20))
        #expect(try SVGTestPixels.draw("\(rule)<path style=\"fill:blue\" \(Self.square)/>").matches(Self.blue, x: 20, y: 20))
    }

    @Test func aRuleOnAGroupIsInherited() throws {
        let pixels: PagePixels = try SVGTestPixels.draw(#"<style>.g{fill:red}</style><g class="g"><path \#(Self.square)/></g>"#)

        #expect(pixels.matches(Self.red, x: 20, y: 20))
    }

    @Test func aStyleElementAfterTheShapeStillApplies() throws {
        let pixels: PagePixels = try SVGTestPixels.draw("<path \(Self.square)/><defs><style type=\"text/css\">path{fill:red}</style></defs>")

        #expect(pixels.matches(Self.red, x: 20, y: 20))
    }

    @Test(arguments: [
        "<style/>", "<style></style>", "<style>.a{fill:</style>", "<style>}}{{</style>", #"<style type="text/x">path{fill:red}</style>"#,
        "<style>:has(g){fill:red}</style>", "<style>.a.b{fill:red}</style>",
    ])
    func unusableSheetsChangeNothing(style: String) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("\(style)<path class=\"a\" fill=\"blue\" \(Self.square)/>")

        #expect(pixels.matches(Self.blue, x: 20, y: 20))
    }

    // MARK: - Opacity

    @Test(arguments: [
        #"fill-opacity="0.5""#, #"opacity="0.5""#, #"opacity="50%""#, #"class="half""#, #"style="opacity:.5""#, #"fill="rgba(0,0,0,0.5)""#,
    ])
    func opacityMakesAShapeTransparent(attributes: String) throws {
        let pixels: PagePixels = try SVGTestPixels.draw("<style>.half{opacity:0.5}</style><path \(attributes) \(Self.square)/>")

        #expect(abs(pixels.color(x: 20, y: 20).alpha - 0.5) < 0.02)
    }

    @Test func opacitiesMultiply() throws {
        let pixels: PagePixels = try SVGTestPixels.draw(#"<g opacity="0.5"><path fill-opacity="0.5" \#(Self.square)/></g>"#)

        #expect(abs(pixels.color(x: 20, y: 20).alpha - 0.25) < 0.02)
    }

    @Test(arguments: [("-1", 0.0), ("7", 1.0), ("x", 1.0)])
    func opacityIsClamped(value: String, expected: Double) throws {
        #expect(abs(try SVGTestPixels.draw("<path opacity=\"\(value)\" \(Self.square)/>").color(x: 20, y: 20).alpha - expected) < 0.01)
    }
}
