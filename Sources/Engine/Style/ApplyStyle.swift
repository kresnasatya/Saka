import Foundation

// MARK: - applyStyle
@MainActor
func applyStyle(
    node: DOMRef,
    cascade: StyleCascade,
    snapshot provided: StyleSnapshot? = nil
) {
    let snapshot: StyleSnapshot = provided ?? profiler.measure("style.snapshot.apply", {
        StyleSnapshotBuilder.build(root: node)
    })
    profiler.measure("style.traverse", {
        applyStyles(from: node, cascade: cascade, snapshot: snapshot)
    })
}

// MARK: - Walk

@MainActor
private func applyStyles(from root: DOMRef, cascade: StyleCascade, snapshot: StyleSnapshot) {
    var open: [OpenStyleNode] = []
    if let node: OpenStyleNode = enter(root, cascade: cascade, snapshot: snapshot, force: false) {
        open.append(node)
    }
    while let last: Int = open.indices.last {
        guard let child: DOMRef = open[last].children.popNext() else {
            leave(open.removeLast(), cascade: cascade)
            continue
        }
        if let node: OpenStyleNode = enter(child, cascade: cascade, snapshot: snapshot, force: open[last].children.force) {
            open.append(node)
        }
    }
}

@MainActor
private func enter(
    _ node: DOMRef,
    cascade: StyleCascade,
    snapshot: StyleSnapshot,
    force: Bool
) -> OpenStyleNode? {
    guard force || node.style.isDirty || node.style.hasDirtyDescendant else {
        profiler.count("style.skipped")
        return nil
    }
    profiler.count("style.visited")
    if node.style.hasDirtyDescendant {
        profiler.count("style.dirtyDescendants")
    }

    let inheritsChange: Bool = restyle(node, cascade: cascade, snapshot: snapshot, force: force)
    let children: [DOMRef] = node.flatChildren
    guard !children.isEmpty else {
        node.dom[style: node.id].clearDirtyDescendants()
        return nil
    }

    let pushedKeys: [SelectorKey]? = node.element.map({ _ in
        let index: Int = snapshot.index(of: node.id) ?? 0
        return profiler.measure("style.apply.push", { cascade.pushAncestor(snapshot, index) })
    })
    let outerTree: NodeID? = cascade.tree
    if let root: NodeID = node.dom.shadowRoot(of: node.id) { cascade.tree = root }
    return OpenStyleNode(
        node: node,
        pushedKeys: pushedKeys,
        outerTree: outerTree,
        children: StyleChildren(nodes: children, force: inheritsChange)
    )
}

@MainActor
private func leave(_ open: OpenStyleNode, cascade: StyleCascade) {
    cascade.tree = open.outerTree
    if let pushedKeys: [SelectorKey] = open.pushedKeys {
        profiler.measure("style.apply.pop", { cascade.popAncestor(pushedKeys) })
    }
    open.node.dom[style: open.node.id].clearDirtyDescendants()
}

// MARK: - One node

@MainActor
private func restyle(
    _ node: DOMRef,
    cascade: StyleCascade,
    snapshot: StyleSnapshot,
    force: Bool
) -> Bool {
    let dom: DOMTree = node.dom
    let direct: Bool = cascade.scope.map({ $0.matches(node) }) ?? true
    let applies: Bool = force || direct || node.style.isDirty
    let oldRevision: UInt64 = node.style.revision
    let placed: LayoutStyle.ChildRule = node.style.computed.layout.childRule
    var inheritsChange: Bool = false
    let oldCustom: CustomProperties = node.style.customProperties
    let oldRootFontSize: CGFloat? = node.flatParent == nil ? node.style.computed.text.font.size : nil
    if applies {
        if force {
            profiler.count("style.apply.force")
        } else if direct {
            profiler.count("style.apply.direct")
        } else {
            profiler.count("style.apply.dirtyNode")
        }
        let forceOnly: Bool = force && !direct && !node.style.isDirty
        if forceOnly {
            let oldText: TextStyle = node.style.computed.text
            let changed: Bool? = dom[style: node.id].reapplyInherited(
                parent: node.flatParent?.style.computed,
                document: cascade.document
            )
            if let changed {
                dom[style: node.id].customProperties = node.flatParent?.style.customProperties ?? .none
                if changed {
                    cascade.recordInherited(node, oldText: oldText)
                }
                inheritsChange = changed
            } else {
                let old: ComputedStyle = node.style.computed
                cascade.record(node, old: old)
                let index: Int = snapshot.index(of: node.id) ?? 0
                profiler.measure("style.apply.node", {
                    applyNodeStyle(node: node, cascade: cascade, snapshot: snapshot, index: index)
                })
                inheritsChange = old.text != node.style.computed.text
            }
        } else {
            let old: ComputedStyle = node.style.computed
            cascade.record(node, old: old)
            let index: Int = snapshot.index(of: node.id) ?? 0
            profiler.measure("style.apply.node", {
                applyNodeStyle(node: node, cascade: cascade, snapshot: snapshot, index: index)
            })
            inheritsChange = old.text != node.style.computed.text
        }
        inheritsChange = inheritsChange || oldCustom != node.style.customProperties
    }
    if placed != node.style.computed.layout.childRule {
        for child in node.flatChildren { dom[style: child.id].markAll() }
    }
    // CSS Cascading 4 §7.3.2: an explicit inherit follows every change of the parent.
    if oldRevision != node.style.revision {
        for child in node.flatChildren where child.style.dependencies.contains(.parent) { dom[style: child.id].markAll() }
    }
    if let oldRootFontSize {
        let rootFontSize: CGFloat = node.style.computed.text.font.size
        cascade.setRootFontSize(rootFontSize)
        if rootFontSize != oldRootFontSize {
            for child in node.flatChildren {
                _ = StyleInvalidation.markDependents(child, on: .rootFont)
            }
        }
    }
    return inheritsChange
}

@MainActor
private let inheritedTextKeys: Set<String> = Set(StyleProperty.inherited.map(\.cssName))

@MainActor
private func applyNodeStyle(
    node: DOMRef,
    cascade: StyleCascade,
    snapshot: StyleSnapshot,
    index: Int
) {

    let isCacheable: Bool = canCacheStyle(of: node, cascade: cascade)
    if isCacheable, node.element == nil, reuseStyle(for: [], of: node, cascade: cascade) { return }

    var newStyle: [String: String] = [:]
    var matched: [Int] = []

    if let element: ElementRef = node.element {
        profiler.count("style.elements")
        newStyle = PresentationalHints.declarations(tag: element.tag, attributes: element.attributes)
        if let direction = TextDirectionResolver.resolve(snapshot, index) {
            newStyle["direction"] = direction.rawValue
        }
        if ListHints.apply(to: element.tag) {
            newStyle.merge(ListHints.declarations(for: node, direction: newStyle["direction"].map({ TextDirection(cssValue: $0) })), uniquingKeysWith: { $1 })
        }

        if TableHints.apply(to: element.tag) {
            newStyle.merge(TableHints.declarations(for: node), uniquingKeysWith: { $1 })
        }

        let subject: StyleSubject = StyleSubject(index: index, tree: cascade.tree, shadowRoot: node.dom.shadowRoot(of: node.id))
        if subject.tree == nil, subject.shadowRoot == nil {
            matched = matchingDocumentRules(cascade: cascade, snapshot: snapshot, index: index)
            if isCacheable, reuseStyle(for: matched, of: node, cascade: cascade) { return }
            applyDocumentRules(matched, to: &newStyle, cascade: cascade)
        } else {
            for body: [String: String] in cascade.rules.declarations(for: subject, snapshot, cascade) {
                newStyle.merge(body, uniquingKeysWith: { $1 })
            }
        }
    }

    profiler.measure("style.apply.inline", {
        if let element = node.element,
            let inlineStyle = element.attributes["style"]
        {
            for (property, value) in CSSParser(inlineStyle).body() {
                newStyle[property] = value
            }
        }
    })

    let dom: DOMTree = node.dom
    let usesVariables: Bool = profiler.measure("style.apply.variables", {
        let inherited: CustomProperties = node.flatParent?.style.customProperties ?? .none
        guard CustomProperties.usesVariables(newStyle) else {
            dom[style: node.id].customProperties = inherited
            return false
        }
        let custom: CustomProperties = CustomProperties(declarations: newStyle, inherited: inherited)
        newStyle = custom.substituted(into: newStyle)
        dom[style: node.id].customProperties = custom
        return true
    })

    let takesFromParent: Bool = WideKeyword.resolve(in: &newStyle, parent: node.flatParent?.style.computed)

    profiler.measure("style.apply.post", {
        if cascade.media.preferences.usesForcedColors {
            applyForcedColors(to: &newStyle, tag: node.element?.tag)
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
        if let tag: String = node.element?.tag, tag != "br", node.flatParent?.style.computed.layout.placesOwnChildren == true {
            if LayoutStyle.Position(css: newStyle["position"]) != .absolute {
                newStyle["display"] = LayoutStyle.Display.blockified(newStyle["display"])
            }
            // CSS Grid 1 §5.1 and CSS Flexbox 1 §3: float and clear have no effect on an item.
            newStyle["float"] = nil
            newStyle["clear"] = nil
        } else if node.flatParent?.style.computed.layout.childRule == .table {
            newStyle["float"] = nil
            newStyle["clear"] = nil
        }

        let textDeclarations: [String: String]? = usesVariables
            ? nil
            : newStyle.filter({ inheritedTextKeys.contains($0.key) })

        dom[style: node.id].apply(
            newStyle,
            parent: node.flatParent?.style.computed,
            textDeclarations: textDeclarations,
            document: cascade.document
        )
        if takesFromParent || node.element?.tag == "th" || node.element?.tag == "table" || ListHints.isList(node.element?.tag) { dom[style: node.id].noteParentDependency() }
        if isCacheable, !usesVariables, let parent: SharedStyle = node.flatParent?.style.shared {
            profiler.count("style.cache.store")
            let key: StyleCacheKey = StyleCacheKey(rules: matched, parent: ObjectIdentifier(parent), isElement: node.element != nil)
            cascade.rules.document.styles.store(node.style.resolved, for: key, parent: parent, in: cascade.document)
        }
    })
}

// MARK: - Cached styles

@MainActor
private func canCacheStyle(of node: DOMRef, cascade: StyleCascade) -> Bool {
    guard node.flatParent != nil, !cascade.media.preferences.usesForcedColors else { return false }
    guard let element: ElementRef = node.element else { return true }
    guard cascade.tree == nil, node.dom.shadowRoot(of: node.id) == nil else { return false }
    let tag: String = element.tag
    guard tag != "br", tag != "bdi", !ListHints.apply(to: tag), !TableHints.apply(to: tag) else { return false }
    let attributes: [String: String] = element.attributes
    guard attributes["style"] == nil, attributes["dir"] == nil else { return false }
    return PresentationalHints.declarations(tag: tag, attributes: attributes).isEmpty
}

@MainActor
private func reuseStyle(for matched: [Int], of node: DOMRef, cascade: StyleCascade) -> Bool {
    guard let parent: DOMRef = node.flatParent else { return false }
    let key: StyleCacheKey = StyleCacheKey(rules: matched, parent: ObjectIdentifier(parent.style.shared), isElement: node.element != nil)
    guard let known: ResolvedStyle = cascade.rules.document.styles.style(for: key, in: cascade.document) else { return false }
    profiler.count("style.cache.hit")
    let dom: DOMTree = node.dom
    dom[style: node.id].customProperties = parent.style.customProperties
    dom[style: node.id].adopt(known)
    return true
}

// MARK: - Document rules

@MainActor
private func matchingDocumentRules(
    cascade: StyleCascade,
    snapshot: StyleSnapshot,
    index: Int
) -> [Int] {
    let candidates: [Int] = profiler.measure("style.apply.flags", {
        cascade.rules.document.candidateIndices(
            for: snapshot,
            index: index,
            ancestorKeys: cascade.ancestorKeys
        )
    })
    profiler.count("style.candidates", by: candidates.count)
    profiler.count("style.universalCandidates", by: cascade.rules.document.universalRuleCount)

    var descendantCandidates: Int = 0
    var matched: [Int] = []
    var descendantTrue: Int = 0
    profiler.measure("style.apply.test", {
        for candidate in candidates {
            let (mediaQuery, selector, _) = cascade.rules.document.orderedRules[candidate]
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

@MainActor
private func applyDocumentRules(_ matched: [Int], to newStyle: inout [String: String], cascade: StyleCascade) {
    var bodyWrites: Int = 0
    for rule: Int in matched {
        for (property, value) in cascade.rules.document.orderedRules[rule].2 {
            newStyle[property] = value
            bodyWrites += 1
        }
    }
    profiler.count("style.bodyWrites", by: bodyWrites)
}
