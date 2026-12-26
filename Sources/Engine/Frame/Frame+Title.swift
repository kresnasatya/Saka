// MARK: - Frame title

extension Frame {
    // HTML §3.1.7 "title"
    var documentTitle: String {
        guard let element: NodeID = titleElement else { return "" }
        let text: String = dom.children(of: element).compactMap({ dom.ref($0).text?.text }).joined()
        let words: [Substring.UnicodeScalarView] = Substring(text).unicodeScalars.split(whereSeparator: { Self.asciiWhitespace.contains($0) })
        return words.map({ String($0) }).joined(separator: " ")
    }

    // HTML §3.1.7 "title": without a title element, one is added to the head, and without a head
    // nothing happens.
    func setDocumentTitle(_ value: String) {
        let element: NodeID
        if let existing: NodeID = titleElement {
            element = existing
        } else {
            guard let head: NodeID = dom.children(of: dom.root).first(where: { dom.ref($0).element?.tag == "head" }) else { return }
            element = dom.createElement(tag: "title", attributes: [:])
            _ = insertNodes([element], into: head, before: nil)
        }
        _ = replaceChildren(of: element, with: value.isEmpty ? [] : [dom.createText(value)])
        tab?.browser?.navigationStateChanged()
        showDocumentTitle()
    }

    // MARK: - Helpers

    private static let asciiWhitespace: Set<Unicode.Scalar> = ["\t", "\n", "\u{C}", "\r", " "]

    // HTML §3.1.7 "the title element": the first one in tree order. The title of an SVG picture is
    // another element with the same name.
    private var titleElement: NodeID? {
        var waiting: [NodeID] = [dom.root]
        while let node: NodeID = waiting.popLast() {
            let tag: String? = dom.ref(node).element?.tag
            if tag == "title" { return node }
            if tag != "svg" { waiting.append(contentsOf: dom.children(of: node).reversed()) }
        }
        return nil
    }
}
