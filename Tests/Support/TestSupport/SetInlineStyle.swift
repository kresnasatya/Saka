@testable import Engine

@MainActor
func setInlineStyle(_ element: ElementRef, property: String, value: String) {
    var style: InlineStyle = InlineStyle(element.attributes["style"] ?? "")
    style.set(property, value, isImportant: false)
    element.dom.setAttribute("style", style.text, of: element.id)
}
