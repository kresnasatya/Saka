import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StyleDeclarationTests {
    private static let rules: String = """
        html { width: 600px; } body, div, p { display: block; } #a { color: red; padding: 5px 10px; border: 2px solid blue; width: 300px; font-size: 20px; font-weight: bold; --gap: 4px; }
        #b { box-sizing: border-box; width: 100px; height: 40px; padding: 5px; } .off { display: none; }
        """
    private static let html: String = "<div id=a style='opacity: 0.5; margin: 1px 2px'><span id=s>x</span></div><div id=b>b</div><div id=off class=off><p id=in>x</p></div>"

    // MARK: - Computed

    @Test(arguments: [
        ("c('a').color", "rgb(255, 0, 0)"), ("c('a').opacity", "0.5"), ("c('a').display", "block"), ("c('a').width", "300px"), ("c('a').paddingLeft", "10px"), ("c('a').padding", "5px 10px"),
        ("c('a').margin", "1px 2px"), ("c('a').borderTopWidth", "2px"), ("c('a').border", "2px solid rgb(0, 0, 255)"), ("c('a')['font-size']", "20px"), ("c('a').fontWeight", "700"),
        ("c('a').getPropertyValue('--gap')", "4px"), ("c('s').getPropertyValue('--gap')", "4px"), ("c('s').color", "rgb(255, 0, 0)"), ("c('s').width", "auto"), ("c('s').display", "inline"),
        ("c('b').width + c('b').height", "100px40px"), ("c('b').position", "static"), ("c('b').zIndex", "auto"), ("c('b').transform", "none"), ("c('b').backgroundColor", "rgba(0, 0, 0, 0)"),
        ("c('b').cssFloat", "none"), ("c('b').borderTopWidth", "0px"), ("c('b').cursor", "auto"), ("c('off').display", "none"), ("c('off').width", "auto"), ("c('in').display", "block"),
        ("$('b').style.zIndex = 0; $('b').style.transform = 'translate(3px, 4px)'; c('b').zIndex + c('b').transform", "0matrix(1, 0, 0, 1, 3, 4)"),
        ("var s = c('b'); $('b').style.height = '77px'; s.height", "77px"), ("$('b').setAttribute('class', 'off'); c('b').display", "none"),
    ])
    func aComputedStyleSaysWhatIsUsed(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test(arguments: [
        ("getComputedStyle(document.createElement('p')).display", ""), ("var h = $('b'); h.attachShadow({ mode: 'open' }); h.append($('s')); c('s').display", ""),
        ("getComputedStyle($('a'), '::before').color", ""), ("getComputedStyle($('a'), '').opacity", "0.5"), ("getComputedStyle($('a')).contentVisibility", "undefined"), ("'contentVisibility' in $('a').style", "false"),
        ("getComputedStyle(document.createElement('p')).length", "0"), ("c('a').length > 40 && c('a').item(0) === c('a')[0]", "true"), ("getComputedStyle($('a')) instanceof CSSStyleDeclaration", "true"),
    ])
    func whatHasNoStyleSaysSo(code: String, expected: String) {
        #expect(evaluate(code) == expected)
    }

    @Test(arguments: [
        ("c('a').color = 'blue'", "NoModificationAllowedError"), ("c('a').cssText = ''", "NoModificationAllowedError"), ("c('a').setProperty('color', 'blue')", "NoModificationAllowedError"),
        ("getComputedStyle(document)", "TypeError"), ("getComputedStyle()", "TypeError"), ("new CSSStyleDeclaration()", "TypeError"),
    ])
    func whatIsNotAllowedThrows(code: String, expected: String) {
        #expect(evaluate("var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == expected)
    }

    // MARK: - Inline

    @Test(arguments: [
        ("a.style.opacity", "0.5"), ("a.style.margin + '|' + a.style.marginLeft", "1px 2px|2px"), ("a.style.color", ""), ("a.style.backgroundColor = 'red'; a.style.backgroundColor + c('a').backgroundColor", "redrgb(255, 0, 0)"),
        ("a.style.opacity = ''; a.getAttribute('style').indexOf('opacity') + c('a').opacity", "-11"), ("a.style.opacity = null; a.style.opacity", ""), ("a.style.cssText = 'color: green'; a.getAttribute('style') + c('a').color", "color: greenrgb(0, 128, 0)"),
        ("a.style.setProperty('color', 'green', 'important'); a.style.getPropertyPriority('color') + a.style.color", "importantgreen"), ("a.style.color = 'green !important'; a.style.color", ""),
        ("a.style.setProperty('--x', ' 7px'); a.style.getPropertyValue('--x').trim()", "7px"), ("a.style.removeProperty('opacity') + a.style.opacity", "0.5"), ("a.style.color = 'red; opacity: 1'; a.style.color + a.style.opacity", "0.5"),
        ("a.style.marginTop = '9px'; a.style.margin = '0px'; a.style.margin + c('a').marginTop", "0px0px"), ("b.style.width = '10px'; b.style.cssText", "width: 10px;"), ("[b.style.length, a.style.length].join()", "0,5"),
        ("a.style === a.style", "true"), ("b.style.width = '61px'; b.getBoundingClientRect().width", "61"), ("a.style.border = '1px solid red'; a.style.border + a.style.borderLeftColor", "1px solid redred"),
        ("b.style.backgroundImage = 'url(\"data:image/png;base64,AA\")'; b.style.backgroundImage.indexOf(';base64') > 0", "true"), ("'color' in a.style && !('nothing' in a.style)", "true"),
    ])
    func anInlineStyleIsReadAndWrittenAtOnce(code: String, expected: String) {
        #expect(evaluate("var a = $('a'), b = $('b'); " + code) == expected)
    }

    // MARK: - Privacy

    @Test func aVisitedLinkLooksVisitedButDoesNotSaySo() throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<a id=l href='https://seen.example/'>x</a>", rules: "a { color: blue; }")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.setURL(WebURL("https://page.example/"))
        page.frame.paint()
        #expect(Self.textColors(page) == [BrowserColor(cssName: "blue")])
        page.tab.markVisited("https://seen.example/")
        page.frame.setNeedsRender()
        page.frame.render()
        page.frame.paint()
        #expect(Self.textColors(page) == [BrowserColor(cssName: "purple")])
        #expect(page.frame.js.evaluate("getComputedStyle(document.getElementById('l')).color") == "rgb(0, 0, 255)")
    }

    private static func textColors(_ page: LayoutTestPage) -> [BrowserColor] {
        return page.frame.displayList.compactMap({ (op: DisplayOp) -> BrowserColor? in
            guard case .text(_, _, let color, _) = op else { return nil }
            return color
        })
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: Self.html, rules: Self.rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "helpers", code: "function $(id) { return document.getElementById(id); } function c(id) { return getComputedStyle($(id)); }")
        let text: String = (try? JSONEncoder().encode(code)).flatMap({ String(data: $0, encoding: .utf8) }) ?? "''"
        return page.frame.js.evaluate("String((0, eval)(\(text)))")
    }
}
