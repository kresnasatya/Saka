import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct DOMImplementationTests {
    // DOM §4.5.1 "createHTMLDocument"
    @Test(arguments: [
        ("d.documentElement.outerHTML", "<html><head><title>t</title></head><body></body></html>"),
        ("document.implementation.createHTMLDocument().documentElement.outerHTML", "<html><head></head><body></body></html>"),
        ("document.implementation.createHTMLDocument('').documentElement.outerHTML", "<html><head><title></title></head><body></body></html>"),
        ("document.implementation.createHTMLDocument('<b>').documentElement.outerHTML", "<html><head><title>&lt;b&gt;</title></head><body></body></html>"),
        ("[d instanceof Document, d === document, d.nodeType, d.nodeName, d.constructor === Document, Object.prototype.toString.call(d)]", "true,false,9,#document,true,[object Document]"),
        ("[d.childNodes.length, d.firstChild === d.doctype, d.lastChild === d.documentElement, d.doctype.name, d.doctype.publicId === '', d.doctype.systemId === '']", "2,true,true,html,true,true"),
        ("var e = document.implementation.createHTMLDocument('u'); [e === d, e.title, d.title]", "false,u,t"),
        ("[document.implementation === document.implementation, d.implementation === d.implementation, d.implementation === document.implementation, document.implementation instanceof DOMImplementation]",
            "true,true,false,true"),
        ("[document.implementation.hasFeature(), document.implementation.hasFeature('x', 'y')]", "true,true"), ("d.implementation.createHTMLDocument('u').title", "u"),
    ])
    func aNewDocumentIsReady(code: String, expected: String) {
        #expect(Self.value(of: code) == expected)
    }

    // DOM §4.5.1 "createDocumentType" and §4.6
    @Test(arguments: [
        ("[t.name, t.publicId, t.systemId, t.nodeName, t.nodeType, t.nodeValue, t.textContent]", "svg:a,p,s,svg:a,10,,"),
        ("[t instanceof DocumentType, t instanceof Node, Object.prototype.toString.call(t), t.childNodes.length, t.parentNode]", "true,true,[object DocumentType],0,"),
        ("[t.ownerDocument === document, d.implementation.createDocumentType('a', '', '').ownerDocument === d]", "true,true"),
        ("var c = t.cloneNode(); [c === t, c.name, c.publicId, c.systemId]", "false,svg:a,p,s"), ("t.textContent = 'x'; t.nodeValue = 'x'; t.name", "svg:a"),
        ("d.doctype.remove(); d.insertBefore(t, d.firstChild); [d.doctype === t, d.childNodes.length, t.ownerDocument === d]", "true,2,true"), ("document.implementation.createDocumentType('', 'p', 's').name === ''", "true"),
    ])
    func aDoctypeIsANode(code: String, expected: String) {
        #expect(Self.value(of: "var t = document.implementation.createDocumentType('svg:a', 'p', 's');" + code) == expected)
    }

    @Test(arguments: [
        ("document.implementation.createDocumentType('a')", "TypeError"), ("document.implementation.createDocumentType('a b', '', '')", "InvalidCharacterError"),
        ("document.implementation.createDocumentType('a>', '', '')", "InvalidCharacterError"), ("document.implementation.createDocument(null, 'a')", "NotSupportedError"),
        ("new DOMImplementation()", "TypeError"), ("new DocumentType()", "TypeError"), ("DOMImplementation.prototype.createHTMLDocument.call({})", "TypeError"),
        ("Object.getOwnPropertyDescriptor(Document.prototype, 'implementation').get.call({})", "TypeError"), ("DocumentType.prototype.name", "TypeError"),
    ])
    func whatIsRefused(code: String, expected: String) {
        #expect(Self.value(of: "var name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == expected)
    }

    // MARK: - Helpers

    private static func value(of code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, {
            let js: JSRuntime = JSRuntime(frame: page.frame)
            js.engine.setGlobal("__code", .string(code))
            return js.evaluate("var d = document.implementation.createHTMLDocument('t'); String((0, eval)(__code))")
        })
    }
}
