import Testing

@testable import Engine
@testable import TestSupport

// HTML §2.6.1
@Suite(.serialized)
@MainActor
struct FieldPropertiesTests {
    // HTML §4.10.5.3 and §4.10.11
    @Test(arguments: ["input", "textarea"])
    func lengthsAreNumbers(tag: String) throws {
        try Self.expect("""
            [e.maxLength, e.minLength, (e.maxLength = 5, e.getAttribute('maxlength')), (e.setAttribute('minlength', ' +3x'), e.minLength), (e.setAttribute('maxlength', '-2'), e.maxLength), (e.setAttribute('maxlength', 'x'), e.maxLength), (e.setAttribute('maxlength', '99999999999'), e.maxLength), fails(function () { e.maxLength = -1; }), e.getAttribute('maxlength'), (e.maxLength = 0, e.maxLength)].join()
            """, "-1,-1,5,3,-1,-1,-1,IndexSizeError,99999999999,0", tag: tag)
    }

    @Test(arguments: [
        ("input", "required", "required"), ("textarea", "required", "required"), ("select", "required", "required"), ("input", "readOnly", "readonly"), ("textarea", "readOnly", "readonly"), ("form", "noValidate", "novalidate"),
        ("input", "formNoValidate", "formnovalidate"), ("button", "formNoValidate", "formnovalidate"),
    ])
    func switchesFollowTheirAttribute(tag: String, name: String, attribute: String) throws {
        try Self.expect("[e.\(name), (e.\(name) = 1, e.getAttribute('\(attribute)') === ''), e.\(name), (e.\(name) = false, e.hasAttribute('\(attribute)'))].join()", "false,true,true,false", tag: tag)
    }

    @Test(arguments: [("input", "pattern"), ("input", "min"), ("input", "max"), ("input", "step"), ("input", "placeholder"), ("textarea", "placeholder"), ("button", "value")])
    func textsFollowTheirAttribute(tag: String, name: String) throws {
        try Self.expect("[e.\(name) === '', (e.\(name) = 'a', e.getAttribute('\(name)')), (e.setAttribute('\(name)', 'b'), e.\(name))].join()", "true,a,b", tag: tag)
    }

    // HTML §4.10.19.2
    @Test(arguments: ["input", "textarea"])
    func dirNameFollowsItsAttribute(tag: String) throws {
        try Self.expect("[e.dirName === '', (e.dirName = 'a', e.getAttribute('dirname')), (e.setAttribute('dirname', 'b'), e.dirName)].join()", "true,a,b", tag: tag)
    }

    @Test func otherElementsHaveNone() throws {
        try Self.expect("['maxLength', 'required', 'pattern', 'readOnly', 'noValidate', 'placeholder', 'dirName', 'value'].filter(function (name) { return name in e; }).length + ''", "0", tag: "div")
    }

    private static func expect(_ code: String, _ expected: String, tag: String) throws {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "setUp", code: "function fails(code) { try { code(); return 'no error'; } catch (error) { return error.name; } } var e = document.createElement('\(tag)');")
        #expect(js.evaluate(code) == expected)
    }
}
