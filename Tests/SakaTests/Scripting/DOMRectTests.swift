import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DOMRectTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<html><body><p>x</p></body></html>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    @Test(arguments: [
        ("var r = new DOMRect(10, 20, 30, 40); [r.x, r.y, r.width, r.height, r.top, r.right, r.bottom, r.left]", "10,20,30,40,20,40,60,10"),
        ("var r = new DOMRect(10, 20, -5, -8); [r.top, r.right, r.bottom, r.left]", "12,10,20,5"), ("var r = new DOMRect(); [r.x, r.y, r.width, r.height]", "0,0,0,0"),
        ("var r = new DOMRect(1, 2, 3, 4); r.x = 5; r.width = '6'; [r.x, r.right]", "5,11"), ("var r = new DOMRectReadOnly(1, 2, 3, 4); r.x = 5; [r.x, r instanceof DOMRect]", "1,false"),
        ("var r = DOMRect.fromRect({ x: 1, height: 4 }); [r.x, r.y, r.bottom, r instanceof DOMRect, r instanceof DOMRectReadOnly]", "1,0,4,true,true"),
        ("[JSON.stringify(new DOMRect(1, 2, 3, 4))]", #"{"x":1,"y":2,"width":3,"height":4,"top":2,"right":4,"bottom":6,"left":1}"#), ("[String(new DOMRect()), new DOMRect(NaN).right]", "[object DOMRect],NaN"),
        ("[document.body.getBoundingClientRect() instanceof DOMRect]", "true"),
        ("var p = document.querySelector('p'); [p.parentElement === document.body, document.documentElement.parentElement, p.firstChild.parentElement === p, document.parentElement, new Text().parentElement]", "true,,true,,"),
        ("var h = document.createElement('div'), t = h.attachShadow({ mode: 'open' }).appendChild(document.createElement('b')); [t.parentElement, t.parentNode === h.shadowRoot]", ",true"),
    ])
    func rectsAndParents(code: String, expected: String) {
        #expect(Self.js.evaluate("(function () { return eval(\"\(code)\").join(); })()") == expected)
    }
}
