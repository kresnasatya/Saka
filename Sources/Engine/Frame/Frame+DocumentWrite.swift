// MARK: - document.open, write and close

extension Frame {
    private var writing: DocumentWriting {
        get { state.document.resources.scripts.writing }
        set { state.document.resources.scripts.writing = newValue }
    }

    var hasReplacedPage: Bool { writing.hasReplacedPage }

    // HTML §4.12.1.1: only a script that the parser found, and that does not wait, has a place to write to.
    func noteParserScripts(_ scripts: [NodeID]) {
        let own: [NodeID] = scripts.filter({ dom.attribute("src", of: $0) == nil || (dom.attribute("async", of: $0) == nil && dom.attribute("defer", of: $0) == nil) })
        writing.parserScripts.formUnion(own)
    }

    private var writingScript: NodeID? {
        return js?.runningScripts.compactMap({ $0 }).last(where: { writing.parserScripts.contains($0) })
    }

    // HTML §8.4.3 "document write steps": a file that the parser did not wait for must not replace the page.
    var writingTarget: DocumentWriting.Target {
        if writingScript != nil { return .script }
        if writing.page != nil { return .page }
        let isFile: Bool = js?.currentScript.map({ dom.attribute("src", of: $0) != nil }) ?? false
        return isFile ? .ignored : .closed
    }

    // HTML §8.4.1 "document open steps"
    func openDocument() {
        cancelPageLoad()
        dom.links.documents.pageDoctype = nil
        dom.setAttributeList(AttributeList(), of: dom.root)
        _ = replaceChildren(of: dom.root, with: [])
        state.document.resources.scripts.loaded = []
        writing = DocumentWriting(
            page: WrittenMarkup(at: WrittenMarkup.Place(parent: dom.root, end: nil, isPage: true)), hasReplacedPage: true
        )
        state.document.meta.loaded = true
        setScroll(0)
        showDocumentTitle()
        fitContainer()
    }

    func writeToDocument(_ text: String) -> Bool {
        let script: NodeID? = writingScript
        guard var markup: WrittenMarkup = writtenMarkup(behind: script) else { return false }
        let change: WrittenMarkup.Change = markup.append(text, to: dom)
        keep(markup, behind: script)
        let added: [DOMRef] = change.added.flatMap({ treeToList(dom.ref($0)) })
        show(change, hasTitle: added.contains(where: { dom.tag(of: $0.id) == "title" }) || change.changed.contains(where: { dom.tag(of: $0) == "title" }))
        return added.contains(where: { dom.attribute("id", of: $0.id) != nil })
    }

    private func writtenMarkup(behind script: NodeID?) -> WrittenMarkup? {
        guard let script: NodeID else { return writing.page }
        if let known: WrittenMarkup = writing.besideScripts[script] { return known }
        guard let parent: NodeID = dom.parent(of: script) else { return nil }
        return WrittenMarkup(at: WrittenMarkup.Place(parent: parent, end: dom.nextSibling(of: script), isPage: false))
    }

    private func keep(_ markup: WrittenMarkup, behind script: NodeID?) {
        if let script: NodeID { writing.besideScripts[script] = markup } else { writing.page = markup }
    }

    private func show(_ change: WrittenMarkup.Change, hasTitle: Bool) {
        state.document.resources.scripts.started.subtract(change.fresh)
        state.document.resources.scripts.started.formUnion(change.waiting)
        noteParserScripts(change.fresh)
        noteIdleScripts(change.fresh)
        for parent: NodeID in change.changed.union(change.added.compactMap({ dom.parent(of: $0) })) {
            LayoutInvalidation.childrenChanged(dom.ref(parent))
            setNeedsStyle(dom.ref(parent))
        }
        for node: NodeID in change.added {
            loadNewImages(in: node)
            setNeedsStyleSubtree(dom.ref(node))
        }
        markStructureChanged()
        if change.added.contains(where: { touchesStylesheets(dom.ref($0)) }) || change.changed.contains(where: { dom.tag(of: $0) == "style" }) {
            reloadStylesheets()
        }
        if hasTitle { showDocumentTitle() }
        syncIframes()
        for script: NodeID in change.fresh { runNewScripts(in: dom.ref(script)) }
    }

    // HTML §8.4.2
    func closeDocument() -> Bool {
        guard writingScript == nil, writing.page != nil else { return false }
        writing.page = nil
        return true
    }
}
