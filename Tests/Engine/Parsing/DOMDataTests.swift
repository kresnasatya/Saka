import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct DOMDataTests {
    @Test func payloadsHaveValueSemantics() {
        let element: ElementData = ElementData(tag: "p", attributes: ["id": "a"])
        var copy: ElementData = element
        copy.tag = "div"
        copy.list.set("id", "b")
        #expect(element.tag == "p")
        #expect(element.attributes["id"] == "a")

        let text: DOMTextData = DOMTextData(text: "hello")
        var textCopy: DOMTextData = text
        textCopy.text = "bye"
        #expect(text.text == "hello")
    }
}
