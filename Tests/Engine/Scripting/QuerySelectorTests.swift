import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct QuerySelectorTests {
    private let page: LayoutTestPage = LayoutTestPage(
        html: """
            <html><body><p id="outside" class="x">o</p><div id="box" class="x"><section id="first"><p id="deep" class="x">a</p></section>
            <p id="second" class="x">b</p></div></body></html>
            """,
        rules: ""
    )

    private func evaluate(_ code: String) -> String? {
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page.frame.js.evaluate("var box = document.getElementById('box'); " + code)
    }

    @Test(arguments: [("p", "outside"), (".x", "outside"), ("div p", "deep"), ("#second", "second")])
    func theDocumentGivesTheFirstMatchInTreeOrder(selector: String, expected: String) {
        #expect(evaluate("document.querySelector('\(selector)').id") == expected)
    }

    @Test(arguments: [(".x", "deep,second"), ("em, section , #second", "first,second"), ("#outside,p", "deep,second"), ("body p", "deep,second"), ("section", "first"), ("#outside", ""), ("#box", ""), ("em", "")])
    func anElementSearchesOnlyInsideItself(selector: String, expected: String) {
        #expect(evaluate("Array.from(box.querySelectorAll('\(selector)')).map(function (n) { return n.id; }).join()") == expected)
        #expect(evaluate("var found = box.querySelector('\(selector)'); found === null ? '' : found.id")
            == expected.split(separator: ",").first.map(String.init) ?? "")
    }

    @Test func noMatchIsNull() {
        #expect(evaluate("String(document.querySelector('em') === null && box.querySelector('em') === null)") == "true")
    }

    @Test func aDetachedElementCanBeSearched() {
        #expect(evaluate("""
            var loose = document.createElement('div');
            loose.innerHTML = '<p id="inner">x</p>';
            [loose.querySelector('p').id, document.querySelector('#inner') === null].join('|')
        """) == "inner|true")
    }
}
