// MARK: - HTMLSerializer

// HTML §13.3 "Serializing HTML fragments"
@MainActor
enum HTMLSerializer {
    static func markup(of node: DOMRef) -> String {
        if let text: DOMTextData = node.dom.text(node.id) {
            let isRaw: Bool = node.parent.map({ $0.dom.holdsRawText($0.id) }) ?? false
            return isRaw ? text.text : escaped(text.text, inAttribute: false)
        }
        if let comment: DOMCommentData = node.dom.comment(node.id) {
            return "<!--\(comment.data)-->"
        }
        if let doctype: DOMDoctypeData = node.dom.doctype(node.id) { return "<!DOCTYPE \(doctype.name)>" }
        guard let element: ElementData = node.dom.element(node.id) else { return inner(of: node) }
        let attributes: String = element.list.names
            .map({ " \($0)=\"\(escaped(element.attributes[$0] ?? "", inAttribute: true))\"" })
            .joined()
        let opening: String = "<\(element.tag)\(attributes)>"
        return HTMLParser.selfClosingTags.contains(element.tag) ? opening : "\(opening)\(inner(of: node))</\(element.tag)>"
    }

    static func inner(of node: DOMRef) -> String {
        return node.dom.children(of: node.dom.holder(of: node.id)).map({ markup(of: node.dom.ref($0)) }).joined()
    }

    private static func escaped(_ text: String, inAttribute: Bool) -> String {
        var result: String = ""
        for scalar: Unicode.Scalar in text.unicodeScalars {
            switch scalar {
            case "&": result += "&amp;"
            case "\u{A0}": result += "&nbsp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"" where inAttribute: result += "&quot;"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result
    }
}
