import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GetElementsByTagNameTests {
    private let html: String = """
        <html><head><title>t</title></head><body>
        <div id="outer"><p id="a">x</p><!--p--><div id="inner"><p id="b">y</p></div></div><p id="c">z</p>
        </body></html>
        """

    @Test(arguments: [
        ("p", "a,b,c"), ("P", "a,b,c"), ("div", "outer,inner"), ("video", ""), ("", ""), (".x", ""), ("p, div", ""),
    ])
    func documentFindsTagsInTreeOrder(name: String, expected: String) {
        #expect(evaluate("ids(document.getElementsByTagName('\(name)'))") == expected)
    }

    @Test func documentFindsTheRootAndTheHead() {
        #expect(evaluate("""
            [document.getElementsByTagName('html').length, document.getElementsByTagName('head')[0].children.length].join('|')
        """) == "1|1")
    }

    @Test func anElementSearchesOnlyBelowItself() {
        #expect(evaluate("""
            var outer = document.getElementById('outer');
            [ids(outer.getElementsByTagName('div')), ids(outer.getElementsByTagName('p'))].join('|')
        """) == "inner|a,b")
    }

    @Test func starFindsEveryElementButNoTextOrComment() {
        #expect(evaluate("""
            [
                ids(document.getElementById('outer').getElementsByTagName('*')),
                document.getElementsByTagName('*').length
            ].join('|')
        """) == "a,inner,b|9")
    }

    @Test func aDetachedSubtreeIsSearchedFromItsOwnRootOnly() {
        #expect(evaluate("""
            var loose = document.createElement('section');
            loose.appendChild(document.createElement('VIDEO'));
            [loose.getElementsByTagName('video').length, document.getElementsByTagName('video').length].join('|')
        """) == "1|0")
    }

    @Test func removedElementsAreNoLongerFound() {
        #expect(evaluate("""
            var inner = document.getElementById('inner');
            inner.parentNode.removeChild(inner);
            ids(document.getElementsByTagName('p'))
        """) == "a,c")
    }

    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(
            script: "helper",
            code: "function ids(list) { return Array.from(list).map(function (n) { return n.id; }).join(','); }"
        )
        return page.frame.js.evaluate(code)
    }
}
