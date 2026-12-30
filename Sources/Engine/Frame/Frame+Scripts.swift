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
