import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct GetAttributeTests {
    private func evaluate(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: #"<p id="p" title="t" hidden>x</p><b>y</b>"#, rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        return js.evaluate("""
            var p = document.getElementById('p');
            var b = document.querySelector('b');
            \(code)
        """)
    }

    @Test func aMissingAttributeIsNullAndAnEmptyOneIsNot() {
        let result: String? = evaluate("JSON.stringify([p.getAttribute('title'), p.getAttribute('hidden'), p.getAttribute('lang')])")
        #expect(result == #"["t","",null]"#)
    }

    @Test func aRemovedAttributeIsNull() {
        let result: String? = evaluate("p.removeAttribute('title'); JSON.stringify([p.getAttribute('title')])")
        #expect(result == "[null]")
    }

    @Test func namesAreReadInLowercase() {
        let result: String? = evaluate("JSON.stringify([p.getAttribute('TITLE'), p.hasAttribute('Hidden'), p.hasAttribute('LANG')])")
        #expect(result == #"["t",true,false]"#)
    }

    @Test func namesAreWrittenInLowercase() {
        let result: String? = evaluate("""
            p.setAttribute('Title', 'new');
            p.setAttribute('viewBox', '0 0 1 1');
            p.setAttribute('CLASS', 'on');
            var seen = [p.getAttribute('title'), p.getAttribute('viewBox'), p.getAttribute('viewbox'), p.classList.contains('on')];
            p.removeAttribute('VIEWBOX');
            JSON.stringify(seen.concat(p.hasAttribute('viewBox')))
        """)
        #expect(result == #"["new","0 0 1 1","0 0 1 1",true,false]"#)
    }

    @Test func propertiesOfMissingAttributesStayEmptyStrings() {
        let result: String? = evaluate("var link = document.createElement('link'); JSON.stringify([b.id, link.media, link.href, b.nonce])")
        #expect(result == #"["","","",""]"#)
    }

    @Test func classListAndEventsWorkWithoutTheirAttributes() {
        let result: String? = evaluate("""
            var before = b.classList.length;
            b.classList.add('on');
            var isAllowed = b.dispatchEvent(new Event('click'));
            JSON.stringify([before, b.getAttribute('class'), isAllowed, b.dataset.x === undefined])
        """)
        #expect(result == #"[0,"on",true,true]"#)
    }
}
