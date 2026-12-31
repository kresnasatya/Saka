import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ElementByIDTests {
    private let page: LayoutTestPage = LayoutTestPage(
        html: "<html id=top><body><div id=box><p id=x class=late>1</p></div><p id=y>2</p></body></html>", rules: ""
    )

    // DOM §4.2.4
    @Test(arguments: [
        ("document.getElementById('top') === document.documentElement", "true"),
        ("document.getElementById('none')", "null"),
        ("document.getElementById('')", "null"),
        ("(function () { var p = document.createElement('p'); p.id = 'new'; var before = document.getElementById('new'); document.body.appendChild(p); return [before, document.getElementById('new') === p].join(); })()", ",true"),
        ("(function () { var p = document.createElement('p'); p.id = 'x'; box.insertBefore(p, box.firstChild); return document.getElementById('x') === p; })()", "true"),
        ("(function () { box.firstChild.id = 'z'; return [document.getElementById('x'), document.getElementById('z').className].join(); })()", ",late"),
        ("(function () { box.remove(); return document.getElementById('x'); })()", "null"),
        ("(function () { box.innerHTML = '<b id=q></b>'; return [document.getElementById('x'), document.getElementById('q').tagName].join(); })()", ",B"),
        ("(function () { var f = document.createDocumentFragment(); f.appendChild(box); return [f.getElementById('x').className, f.getElementById('y')].join(); })()", "late,"),
        ("(function () { var r = document.getElementById('y').attachShadow({ mode: 'open' }); r.innerHTML = '<i id=x>s</i>'; return [r.getElementById('x').tagName, document.getElementById('x').tagName].join(); })()", "I,P"),
        ("(function () { document.body.appendChild(box.cloneNode(true)); var first = document.getElementById('x'); return first.parentNode === box; })()", "true"),
    ])
    func theElementThatHasTheIDNowIsFound(code: String, expected: String) {
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        #expect(page.frame.js.evaluate("var box = document.getElementById('box'); String(\(code))") == expected)
    }
}
