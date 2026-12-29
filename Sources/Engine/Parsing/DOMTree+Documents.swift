// MARK: - Documents beside the page

// DOM §4.5: a page can make more documents. Saka keeps each as a tree of its own among the nodes of the
// page, so nodes move between them without a copy.
extension DOMTree {
    func createDocument() -> NodeID {
        links.documents.hasOthers = true
        return createFragment(DOMFragmentData(host: nil, mode: .open, isDocument: true))
    }

    func isDocument(_ id: NodeID) -> Bool {
        return fragment(id)?.isDocument ?? false
    }

    // DOM §4.4 "node document": nil stands for the document of the page.
    func ownerDocument(of id: NodeID) -> NodeID? {
        guard links.documents.hasOthers else { return nil }
        let top: NodeID = treeRoot(of: id)
        if fragment(top)?.template != nil { return links.documents.ofTemplates }
        return isDocument(top) ? top : links.documents.owners[top]
    }

    // HTML §8.5.1: the scripts of the new document are not run.
    func addDocument(parsedFrom markup: String) -> NodeID? {
        let parsed: DOMTree = HTMLParser(body: markup, isScripting: false).parse()
        let copies: [(old: NodeID, new: NodeID)] = copy(parsed.root, from: parsed)
        guard let html: NodeID = copies.first?.new else { return nil }
        noteForms(of: copies, from: parsed)
        let document: NodeID = createDocument()
        if let doctype: DOMDoctypeData = parsed.links.documents.pageDoctype.flatMap({ parsed.doctype($0) }) {
            append(createDoctype(doctype), to: document)
        }
        // HTML §13.2.6.4.3: a document without a head gets an empty one.
        let children: [NodeID] = self.children(of: html)
        if !children.contains(where: { tag(of: $0) == "head" }) {
            let head: NodeID = createElement(tag: "head", attributes: [:])
            if let first: NodeID = children.first { insert(head, before: first, in: html) } else { append(head, to: html) }
        }
        append(html, to: document)
        return document
    }

    // HTML §13.3: the text in these elements is written as it is. A noscript is one of them only where
    // scripts run.
    func holdsRawText(_ id: NodeID) -> Bool {
        guard let tag: String = tag(of: id), HTMLParser.rawTextTags.contains(tag) else { return false }
        return tag != "noscript" || ownerDocument(of: id) == nil
    }
}
