// MARK: - Running the scripts of the page

extension Frame {
    func prepareScripts(_ files: [(index: Int, url: WebURL, body: String)]) -> [ScriptTiming: [PageScript]] {
        let elements: [ElementRef] = treeToList(nodes).compactMap({ $0.element }).filter({ $0.tag == "script" })
        let fetched: [Int: (index: Int, url: WebURL, body: String)] = Dictionary(uniqueKeysWithValues: files.map({ ($0.index, $0) }))
        let external: [PageScript] = Self.externalScripts(in: elements).enumerated().map({ (index: Int, element: ElementRef) -> PageScript in
            let content: PageScript.Content? = fetched[index].map({ .file(address: $0.url.toString(), code: $0.body) })
            return PageScript(element: element, content: content ?? .missing)
        })
        let waiting: [NodeID: PageScript] = Dictionary(uniqueKeysWithValues: external.map({ ($0.element.id, $0) }))
        let scripts: [PageScript] = elements.compactMap({ (element: ElementRef) -> PageScript? in
            if let file: PageScript = waiting[element.id] { return file }
            return Self.isInlineScript(element) && !Self.scriptText(of: element).isEmpty ? PageScript(element: element, content: .inline) : nil
        })
        state.document.resources.scripts.started.formUnion(scripts.map(\.element.id))
        noteParserScripts(scripts.map(\.element.id))
        noteIdleScripts(elements.map(\.id))
        return Dictionary(grouping: scripts, by: { ScriptTiming($0.element.attributes) })
    }

    // HTML §4.12.1.1 "execute the script element": a script that could not be fetched
    // gets an error event, any other external script gets a load event once it has run.
    func runScripts(_ scripts: [PageScript]) {
        for script: PageScript in scripts where !hasReplacedPage {
            let element: ElementRef = script.element
            switch script.content {
            case .inline:
                if dom.isConnected(element.id) { runInlineScript(element) }
            case .file(let address, let code):
                js.run(script: address, code: code, element: element.id, source: address)
                state.document.resources.scripts.loaded.insert(address)
                js.dispatchLoad(element.ref)
            case .missing:
                js.dispatchError(element.ref)
            }
        }
    }
}

// MARK: - Settings of script elements

extension Frame {
    // HTML §4.12.1 "force async"
    func isForcedAsync(_ script: NodeID) -> Bool {
        return state.document.resources.scripts.forcedAsync.contains(script)
    }

    func setForcedAsync(_ isForced: Bool, of script: NodeID) {
        if isForced {
            state.document.resources.scripts.forcedAsync.insert(script)
        } else {
            state.document.resources.scripts.forcedAsync.remove(script)
        }
    }

    // HTML §4.12.1.1 "prepare the script element": a script of the parser that has no code, or a type that Saka does not know, is async from then on.
    func noteIdleScripts(_ scripts: [NodeID]) {
        let idle: [ElementRef] = scripts.compactMap({ dom.ref($0).element }).filter({ (script: ElementRef) -> Bool in
            let attributes: [String: String] = script.attributes
            guard attributes["async"] == nil else { return false }
            return !ScriptType.isKnown(attributes) || (attributes["src"] == nil && Self.scriptText(of: script).isEmpty)
        })
        state.document.resources.scripts.forcedAsync.formUnion(idle.map(\.id))
    }

    // HTML §4.12.1.1, the cloning steps: a copy of a script that started never starts.
    func noteCopiedScripts(in copy: NodeID, of original: NodeID) {
        let copies: [NodeID] = dom.scripts(in: copy)
        guard !copies.isEmpty else { return }
        state.document.resources.scripts.forcedAsync.formUnion(copies.filter({ dom.attribute("async", of: $0) == nil }))
        for (old, new): (NodeID, NodeID) in zip(dom.scripts(in: original), copies) where state.document.resources.scripts.started.contains(old) {
            state.document.resources.scripts.started.insert(new)
        }
    }

    func adoptScript(_ script: NodeID, from old: NodeID, of source: Frame) {
        if source.state.document.resources.scripts.started.contains(old) { state.document.resources.scripts.started.insert(script) }
        if source.isForcedAsync(old) { setForcedAsync(true, of: script) }
    }
}
