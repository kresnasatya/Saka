import Testing

@testable import Engine
@testable import TestSupport

// CSSOM View §5
@Suite(.serialized)
@MainActor
struct ElementsFromPointTests {
    private static let rules: String = "html, body, div, p { display: block; margin: 0; padding: 0; } body { height: 500px; } #a, #b { height: 100px; width: 100px; } #b { margin-top: -50px; }"
    private static let boxes: String = "<div id=a></div><div id=b></div>"

    @Test(arguments: [
        ("", "50, 75", "b,a,body,html"), ("", "50, 25", "a,body,html"), ("", "300, 25", "body,html"), ("", "300, 590", "html"), ("#a { position: relative; }", "50, 75", "a,b,body,html"),
        ("#b { pointer-events: none; }", "50, 75", "a,body,html"), ("#b { visibility: hidden; }", "50, 75", "a,body,html"), ("#a { transform: translate(200px, 0px); }", "250, 75", "a,body,html"),
        ("html, body { pointer-events: none; } #a, #b { pointer-events: auto; }", "50, 75", "b,a,html"),
    ])
    func everyBoxIsNamedFromTheTop(rules: String, point: String, expected: String) {
        #expect(evaluate(Self.boxes, rules, "names(document.elementsFromPoint(\(point)))") == expected)
    }

    @Test(arguments: ["-1, 5", "5, -1", "9999, 5", "5, 9999", "NaN, 5"])
    func nothingIsOutsideTheViewport(point: String) {
        #expect(evaluate(Self.boxes, "", "try { names(document.elementsFromPoint(\(point))) } catch (error) { error.name }") == (point.hasPrefix("NaN") ? "TypeError" : ""))
    }

    @Test(arguments: [
        ("<p id=p>x <b id=b2><i id=i>word</i></b></p>", "", "i,b2,p,body,html"), ("<p id=p>x <b id=b2><i id=i>word</i></b></p>", "#b2 { pointer-events: none; } #i { pointer-events: auto; }", "i,p,body,html"),
        ("<p id=p><b id=b2>one<i id=i>word</i></b></p>", "#i { padding: 5px; border: 1px solid red; }", "i,b2,p,body,html"), ("<p id=p><button id=i>word</button></p>", "", "i,p,body,html"),
    ])
    func inlineBoxesCountToo(html: String, rules: String, expected: String) {
        #expect(evaluate(html, rules, "var r = document.getElementById('i').getBoundingClientRect(); names(document.elementsFromPoint(r.left + r.width / 2, r.top + r.height / 2))") == expected)
    }

    @Test func theFirstOneIsWhatElementFromPointGives() {
        #expect(evaluate("<p id=p>x <b id=b2>word</b></p>" + Self.boxes, "#p { width: 300px; }", """
            var wrong = 0; for (var x = 0; x < 320; x += 7) for (var y = 0; y < 200; y += 7) if (document.elementsFromPoint(x, y)[0] !== document.elementFromPoint(x, y)) wrong++; String(wrong)
        """) == "0")
    }

    // DOM §4.8 "retarget"
    @Test func aShadowTreeHasItsOwnList() {
        #expect(evaluate("<div id=host></div>", "", """
            var root = host.attachShadow({ mode: 'open' }); root.innerHTML = '<div id=deep style="display: block; height: 50px"><div id=deeper style="display: block; height: 50px"></div></div>';
            names(document.elementsFromPoint(50, 30)) + ' ' + names(root.elementsFromPoint(50, 30))
        """) == "host,body,html deeper,deep")
    }

    @Test func anotherDocumentHasNoBoxes() {
        #expect(evaluate(Self.boxes, "", "names(document.implementation.createHTMLDocument('').elementsFromPoint(50, 30))") == "")
        #expect(evaluate(Self.boxes, "", "var seen; try { document.elementsFromPoint(5); } catch (error) { seen = error.name; } seen + Array.isArray(document.elementsFromPoint(5, 5))") == "TypeErrortrue")
    }

    private func evaluate(_ html: String, _ rules: String, _ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<html id=html><body id=body>\(html)</body></html>", rules: Self.rules + rules)
        return withExtendedLifetime(page, { () -> String? in
            let js: JSRuntime = JSRuntime(frame: page.frame)
            page.frame.setJSRuntime(js)
            js.run(script: "setUp", code: "function names(list) { return list.map(function (e) { return e.id; }).join(); } var host = document.getElementById('host');")
            js.engine.setGlobal("__code", .string(code))
            return js.evaluate("(0, eval)(__code)")
        })
    }
}
