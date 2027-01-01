import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.16.3
@Suite(.serialized)
@MainActor
struct FormPseudoclassTests {
    nonisolated private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    private static let fields: String = """
        <div id="w"><input id="on" type="CHECKBOX" checked><input id="off" type="checkbox"><input id="r1" type="radio" checked><input id="r2" type="radio"><input id="t" type="text" checked><p id="p" checked>x</p></div>
        <select id="s"><option id="o1">1</option><option id="o2" selected>2</option></select>
        <select id="u"><option id="u1" disabled>1</option><optgroup><option id="u2">2</option></optgroup><option id="u3">3</option></select>
        <select id="m" multiple><option id="m1">1</option><option id="m2" selected>2</option><option id="m3" selected>3</option></select>
        <select id="z" size="3"><option id="z1">1</option></select>
        """
    private static let disabled: String = """
        <fieldset id="f" disabled><legend><input id="i1"></legend><legend><input id="i2"></legend><div><button id="b1">x</button></div><fieldset id="f2"><legend><input id="i3"></legend></fieldset></fieldset>
        <select id="s" disabled><option id="o1">1</option></select><select id="s2"><optgroup id="g" disabled><option id="o2">2</option></optgroup><option id="o3" disabled>3</option></select>
        <textarea id="t" disabled></textarea><button id="b2" disabled="false">x</button><button id="b3">x</button><a id="a" disabled>x</a><p id="p" disabled>x</p>
        """

    // MARK: - Matching

    @Test(arguments: [
        (":checked", "on,r1,o2,u2,m2,m3"), ("input:checked", "on,r1"), (":CHECKED", "on,r1,o2,u2,m2,m3"), ("input:not(:checked)", "off,r2,t"), ("#s option:checked", "o2"), ("div:has(> :checked)", "w"), (":checked + input", "off,r2"),
        ("option:checked:disabled", ""), (":checkedd", ""),
    ])
    func checkedFieldsMatch(selector: String, expected: String) {
        #expect(LayoutTestPage(html: Self.fields, rules: "").found(selector) == expected)
    }

    @Test(arguments: [
        (":disabled", "f,i2,b1,f2,i3,s,g,o2,o3,t,b2"), (":enabled", "i1,o1,s2,b3"), ("button:not(:disabled)", "b3"), ("a:disabled, a:enabled, p:disabled, p:enabled", ""), ("select:disabled > option", "o1"),
    ])
    func disabledFieldsMatch(selector: String, expected: String) {
        #expect(LayoutTestPage(html: Self.disabled, rules: "").found(selector) == expected)
    }

    // Selectors 4 §15: a pseudo-class counts like a class.
    @Test(arguments: [
        ("input:checked { color: red } input { color: blue }", true), ("input:enabled { color: red } input { color: blue }", true), ("input:checked { color: blue } #on { color: red }", true), ("input:checked { color: red } input.k { color: blue }", false),
        ("html:root input { color: red } html input { color: blue }", true),
    ])
    func aPseudoclassCounts(rules: String, isRed: Bool) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<input id=\"on\" class=\"k\" type=\"checkbox\" checked>", rules: rules)
        #expect((try #require(page.firstElement(id: "on")).style.computed.text.color == Self.red) == isRed)
    }

    // MARK: - Later changes

    @Test(arguments: [
        ([.check("c", true)], "c,n,x"), ([.attribute("checked", of: "c", to: "")], "c,n,x"), ([.check("c", true), .check("c", false)], ""), ([.check("c", true), .attribute("type", of: "c", to: "text")], ""),
        ([.attribute("disabled", of: "b", to: "")], "b,y"), ([.attribute("disabled", of: "g", to: "")], "g,b,y"), ([.attribute("disabled", of: "g", to: ""), .attribute("disabled", of: "g", to: nil)], ""),
    ] as [([PageEdit], String)])
    func aChangeIsNoticed(edits: [PageEdit], expected: String) {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<input id=\"c\" type=\"checkbox\"><p id=\"n\">1</p><div id=\"d\"><i id=\"x\">2</i></div><fieldset id=\"g\"><button id=\"b\">3</button><i id=\"y\">4</i></fieldset>",
            rules: ":checked, :checked + p, :checked ~ div i, :disabled, :disabled + i { background-color: red }"
        )
        page.apply([edits])
        let styled: [String] = ["c", "n", "d", "x", "g", "b", "y"].filter({ page.firstElement(id: $0)?.ref.style.computed.visual.background.color == Self.red })
        #expect(styled.joined(separator: ",") == expected)
    }

    // MARK: - Validity

    @Test(arguments: [
        (":invalid", "f,a,c,e,f2,o"), (":valid", "b,d,g,s,i,s2,j"), (":required", "a,b,c,o,q"), (":optional", "d,e,i"), ("input:not(:invalid):not(:valid)", "h,q"), ("form:has(#a:invalid)", "f"), ("form:invalid > button", "g,k"), ("fieldset:is(:valid, :invalid)", "s,s2"),
        (":INVALID:required", "a,c,o"), (":user-invalidd", ""),
    ])
    func fieldsMatchByTheirValue(selector: String, expected: String) {
        let html: String = """
            <form id=f><input id=a required><input id=b value=x required><textarea id=c required></textarea><select id=d></select><input id=e type=email value=x><input id=h type=hidden required><button id=g>x</button><button id=k type=button>x</button></form>
            <form id=f2><fieldset id=s><input id=i><p id=p>x</p></fieldset><fieldset id=s2><input id=j type=range required></fieldset></form><input id=o form=f2 required><input id=q disabled required>
            """
        #expect(LayoutTestPage(html: html, rules: "").found(selector) == expected)
    }
}
