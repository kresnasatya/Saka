import Foundation

// MARK: - applyStyle

func applyStyle(_ input: consuming StyleInput) -> StyleResult {
    var pass: StylePass = StylePass(input)
    profiler.measure("style.traverse", { pass.run() })
    return pass.finish()
}

// MARK: - Walk

extension StylePass {
    mutating func run() {
        var open: [OpenStyleNode] = []
        if let node: OpenStyleNode = enter(snapshot.root, force: false) {
            open.append(node)
        }
        while let last: Int = open.indices.last {
            guard let child: Int = open[last].children.popNext() else {
                leave(open.removeLast())
                continue
            }
            if let node: OpenStyleNode = enter(child, force: open[last].children.force) {
                open.append(node)
            }
        }
    }

    private mutating func enter(_ index: Int, force: Bool) -> OpenStyleNode? {
        guard force || columns.isDirty(index) || columns.hasDirtyDescendant(index) else {
            profiler.count("style.skipped")
            return nil
        }
        profiler.count("style.visited")
        if columns.hasDirtyDescendant(index) {
            profiler.count("style.dirtyDescendants")
        }

        let inheritsChange: Bool = restyle(index, force: force)
        let children: [NodeID] = snapshot.flatChildren(of: index)
        guard !children.isEmpty else {
            columns.clearDirtyDescendants(index)
            return nil
        }

        let pushedKeys: [SelectorKey]? = snapshot.isElement(index)
            ? profiler.measure("style.apply.push", { progress.ancestorKeys.push(snapshot, index) })
            : nil
        let outerTree: NodeID? = progress.tree
        if let root: NodeID = snapshot.shadowRoot(of: index) { progress.tree = root }
        return OpenStyleNode(
            index: index,
            pushedKeys: pushedKeys,
            outerTree: outerTree,
            children: StyleChildren(nodes: children, force: inheritsChange)
        )
    }

    private mutating func leave(_ open: OpenStyleNode) {
        progress.tree = open.outerTree
        if let pushedKeys: [SelectorKey] = open.pushedKeys {
            profiler.measure("style.apply.pop", { progress.ancestorKeys.pop(pushedKeys) })
        }
        columns.clearDirtyDescendants(open.index)
    }

    // MARK: - One node

    private mutating func restyle(_ index: Int, force: Bool) -> Bool {
        let id: NodeID = NodeID(index: index)
        let direct: Bool = cascade.scope.map({ $0.matches(id) }) ?? false
        let applies: Bool = force || direct || columns.isDirty(index)
        let oldRevision: UInt64 = columns.revision(index)
        let placed: LayoutStyle.ChildRule = columns.childRule(index)
        var inheritsChange: Bool = false
        let oldCustom: CustomProperties = columns.customProperties(index)
        let flatParent: Int? = snapshot.flatParent(of: index)
        let oldRootFontSize: CGFloat? = flatParent == nil ? columns.text(index).font.size : nil
        if applies {
            if force {
                profiler.count("style.apply.force")
            } else if direct {
                profiler.count("style.apply.direct")
            } else {
                profiler.count("style.apply.dirtyNode")
            }
            let forceOnly: Bool = force && !direct && !columns.isDirty(index)
            if forceOnly {
                let oldText: TextStyle = columns.text(index)
                let changed: Bool? = columns.reapplyInherited(
                    at: index,
                    parent: parentStyle(flatParent),
                    in: progress.surroundings
                )
                if let changed {
                    columns.setCustomProperties(flatParent.map({ columns.customProperties($0) }) ?? .none, at: index)
                    if changed {
                        progress.applied.recordInherited(id, oldText: oldText)
                    }
                    inheritsChange = changed
                } else {
                    inheritsChange = applyFull(index, parent: flatParent)
                }
            } else {
                inheritsChange = applyFull(index, parent: flatParent)
            }
            inheritsChange = inheritsChange || oldCustom != columns.customProperties(index)
        }
        if placed != columns.childRule(index) {
            markChildren(of: index)
        }
        // CSS Cascading 4 §7.3.2: an explicit inherit follows every change of the parent.
        if oldRevision != columns.revision(index) {
            markParentDependents(of: index)
        }
        if let oldRootFontSize {
            let rootFontSize: CGFloat = columns.text(index).font.size
            setRootFontSize(rootFontSize)
            if rootFontSize != oldRootFontSize {
                for child: NodeID in snapshot.flatChildren(of: index) {
                    markDependents(under: child.index, on: .rootFont)
                }
            }
        }
        return inheritsChange
    }

    private mutating func applyFull(_ index: Int, parent: Int?) -> Bool {
        let old: ComputedStyle = columns.computed(index)
        progress.applied.record(NodeID(index: index), old: old)
        profiler.measure("style.apply.node", { applyNodeStyle(index, flatParent: parent) })
        return old.text != columns.text(index)
    }

    private mutating func applyNodeStyle(_ index: Int, flatParent: Int?) {
        let content: StyleContent = snapshot.node(index).content
        let isCacheable: Bool = canCacheStyle(index, content: content, hasParent: flatParent != nil)
        if isCacheable, content.tag == nil, reuseStyle(for: [], at: index, parent: flatParent) { return }

        var newStyle: [String: String] = [:]
        var matched: [Int] = []

        if let tag: String = content.tag {
            profiler.count("style.elements")
            newStyle = PresentationalHints.declarations(tag: tag, attributes: content.attributes)
            if let direction = TextDirectionResolver.resolve(snapshot, index) {
                newStyle["direction"] = direction.rawValue
            }
            if ListHints.apply(to: tag) {
                newStyle.merge(
                    ListHints.declarations(
                        in: snapshot,
                        at: index,
                        direction: newStyle["direction"].map({ TextDirection(cssValue: $0) }),
                        parentDirection: parentStyle(flatParent)?.text.direction
                    ),
                    uniquingKeysWith: { $1 }
                )
            }

            if TableHints.apply(to: tag) {
                newStyle.merge(
                    TableHints.declarations(in: snapshot, at: index, parentAlign: parentStyle(flatParent)?.text.align),
                    uniquingKeysWith: { $1 }
                )
            }

            let subject: StyleSubject = StyleSubject(index: index, tree: progress.tree, shadowRoot: snapshot.shadowRoot(of: index))
            if subject.tree == nil, subject.shadowRoot == nil {
                matched = matchingDocumentRules(index)
                if isCacheable, reuseStyle(for: matched, at: index, parent: flatParent) { return }
                applyDocumentRules(matched, to: &newStyle)
            } else {
                for body: [String: String] in cascade.rules.declarations(
                    for: subject,
                    snapshot,
                    ancestorKeys: progress.ancestorKeys,
                    media: cascade.media
                ) {
                    newStyle.merge(body, uniquingKeysWith: { $1 })
                }
            }
        }

        profiler.measure("style.apply.inline", {
            if content.tag != nil, let inlineStyle = content.attributes["style"] {
                for (property, value) in CSSParser(inlineStyle).body() {
                    newStyle[property] = value
                }
            }
        })

        var custom: CustomProperties = .none
        let usesVariables: Bool = profiler.measure("style.apply.variables", {
            let inherited: CustomProperties = flatParent.map({ columns.customProperties($0) }) ?? .none
            guard CustomProperties.usesVariables(newStyle) else {
                custom = inherited
                return false
            }
            custom = CustomProperties(declarations: newStyle, inherited: inherited)
            newStyle = custom.substituted(into: newStyle)
            return true
        })

        let parent: ComputedStyle? = parentStyle(flatParent)
        let takesFromParent: Bool = WideKeyword.resolve(in: &newStyle, parent: parent)

        profiler.measure("style.apply.post", {
            if cascade.media.preferences.usesForcedColors {
                applyForcedColors(to: &newStyle, tag: content.tag)
            }

            if newStyle["overflow"] == nil {
                let scrolls: Bool = newStyle["overflow-y"] == "scroll" || newStyle["overflow-x"] == "scroll"
                let hides: Bool = newStyle["overflow-y"] == "hidden" || newStyle["overflow-x"] == "hidden"
                if scrolls {
                    newStyle["overflow"] = "scroll"
                } else if hides {
                    newStyle["overflow"] = "hidden"
                }
            }

            // CSS Grid 1 §6.1 and CSS Flexbox 1 §4: items are blockified. A line break is not an item.
            if let tag: String = content.tag, tag != "br", parent?.layout.placesOwnChildren == true {
                if LayoutStyle.Position(css: newStyle["position"]) != .absolute {
                    newStyle["display"] = LayoutStyle.Display.blockified(newStyle["display"])
                }
                // CSS Grid 1 §5.1 and CSS Flexbox 1 §3: float and clear have no effect on an item.
                newStyle["float"] = nil
                newStyle["clear"] = nil
            } else if parent?.layout.childRule == .table {
                newStyle["float"] = nil
                newStyle["clear"] = nil
            }

            let textDeclarations: [String: String]? = usesVariables
                ? nil
                : newStyle.filter({ inheritedTextKeys.contains($0.key) })

            columns.adopt(ResolvedStyle(
                newStyle,
                parent: parent,
                textDeclarations: textDeclarations,
                in: progress.surroundings
            ), custom: custom, at: index)
            if takesFromParent || content.tag == "th" || content.tag == "table" || ListHints.isList(content.tag) { columns.noteParentDependency(at: index) }
            if isCacheable, !usesVariables, let flatParent: Int = flatParent {
                profiler.count("style.cache.store")
                let parentShared: SharedStyle = columns.shared(flatParent)
                let key: StyleCacheKey = StyleCacheKey(rules: matched, parent: ObjectIdentifier(parentShared), isElement: content.tag != nil)
                cascade.rules.document.styles.store(columns.resolved(index), for: key, parent: parentShared, in: progress.surroundings.document)
            }
        })
    }

    // MARK: - Cached styles

    private func canCacheStyle(_ index: Int, content: StyleContent, hasParent: Bool) -> Bool {
        guard hasParent, !cascade.media.preferences.usesForcedColors else { return false }
        guard let tag: String = content.tag else { return true }
        guard progress.tree == nil, snapshot.shadowRoot(of: index) == nil else { return false }
        guard tag != "br", tag != "bdi", !ListHints.apply(to: tag), !TableHints.apply(to: tag) else { return false }
        guard content.attributes["style"] == nil, content.attributes["dir"] == nil else { return false }
        return PresentationalHints.declarations(tag: tag, attributes: content.attributes).isEmpty
    }

    private mutating func reuseStyle(for matched: [Int], at index: Int, parent: Int?) -> Bool {
        guard let parent else { return false }
        let key: StyleCacheKey = StyleCacheKey(
            rules: matched,
            parent: ObjectIdentifier(columns.shared(parent)),
            isElement: snapshot.isElement(index)
        )
        guard let known: ResolvedStyle = cascade.rules.document.styles.style(for: key, in: progress.surroundings.document) else { return false }
        profiler.count("style.cache.hit")
        columns.adopt(known, custom: columns.customProperties(parent), at: index)
        return true
    }

    // MARK: - Document rules

    private func matchingDocumentRules(_ index: Int) -> [Int] {
        let document: RuleIndex = cascade.rules.document
        let candidates: [Int] = profiler.measure("style.apply.flags", {
            document.candidateIndices(
                for: snapshot,
                index: index,
                ancestorKeys: progress.ancestorKeys
            )
        })
        profiler.count("style.candidates", by: candidates.count)
        profiler.count("style.universalCandidates", by: document.universalRuleCount)

        var descendantCandidates: Int = 0
        var matched: [Int] = []
        var descendantTrue: Int = 0
        profiler.measure("style.apply.test", {
            for candidate in candidates {
                let (mediaQuery, selector, _) = document.orderedRules[candidate]
                let isDescendant: Bool = isDescendantRule(selector)
                if isDescendant { descendantCandidates += 1 }
                guard cascade.media.matches(mediaQuery), selector.matches(snapshot, index) else { continue }
                matched.append(candidate)
                if isDescendant { descendantTrue += 1 }
            }
        })
        profiler.count("style.descendantCandidates", by: descendantCandidates)
        profiler.count("style.descendantTrue", by: descendantTrue)
        profiler.count("style.matchesTrue", by: matched.count)
        return matched
    }

    private func applyDocumentRules(_ matched: [Int], to newStyle: inout [String: String]) {
        var bodyWrites: Int = 0
        for rule: Int in matched {
            for (property, value) in cascade.rules.document.orderedRules[rule].2 {
                newStyle[property] = value
                bodyWrites += 1
            }
        }
        profiler.count("style.bodyWrites", by: bodyWrites)
    }
}

private let inheritedTextKeys: Set<String> = Set(StyleProperty.inherited.map(\.cssName))
