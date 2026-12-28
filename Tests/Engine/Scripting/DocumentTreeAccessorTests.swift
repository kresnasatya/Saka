import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DocumentTreeAccessorTests {
    private func evaluate(_ code: String, html: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page.frame.js.evaluate(code)
    }

    @Test func headAndBodyAreTheElementsOfThePage() {
        #expect(evaluate(
            "[document.head.getAttribute('id'), document.body.getAttribute('id')].join('|')",
            html: "<html><head id=\"h\"><title>t</title></head><body id=\"b\"><p>x</p></body></html>"
        ) == "h|b")
    }

    @Test func onlyAChildOfTheRootCounts() {
        #expect(evaluate("""
            var root = document.documentElement;
            var inner = document.createElement('body');
            document.body.appendChild(inner);
            inner.setAttribute('id', 'inner');
            var outer = document.body.getAttribute('id');
            root.removeChild(document.body);
            [outer, document.body === null].join('|')
        """, html: "<html><body id=\"b\"><p>x</p></body></html>") == "b|true")
    }

    @Test func aRemovedHeadIsNull() {
        #expect(evaluate("""
            if (document.head) document.documentElement.removeChild(document.head);
            String(document.head === null)
        """, html: "<html><head><title>t</title></head><body><p>x</p></body></html>") == "true")
    }

    @Test func aFramesetCountsAsTheBody() {
        #expect(evaluate("""
            var root = document.documentElement;
            root.removeChild(document.body);
            var frames = document.createElement('frameset');
            frames.setAttribute('id', 'f');
            root.appendChild(frames);
            document.body.getAttribute('id')
        """, html: "<html><body><p>x</p></body></html>") == "f")
    }
}
