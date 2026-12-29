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
        node.style.clearDirtyDescendants()
        return nil
    }

    let pushedKeys: [SelectorKey]? = node.element.map({ _ in
        let index: Int = snapshot.index(of: node.id) ?? 0
        return profiler.measure("style.apply.push", { cascade.ancestorKeys.push(snapshot, index) })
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
        profiler.measure("style.apply.pop", { cascade.ancestorKeys.pop(pushedKeys) })
    }
    open.node.style.clearDirtyDescendants()
}

// MARK: - One node

@MainActor
private func restyle(
    _ node: DOMRef,
    cascade: StyleCascade,
    snapshot: StyleSnapshot,
    force: Bool
) -> Bool {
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
            let changed: Bool? = node.style.reapplyInherited(
                parent: node.flatParent?.style.computed,
                document: cascade.document
            )
            if let changed {
                node.style.customProperties = node.flatParent?.style.customProperties ?? .none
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
        for child in node.flatChildren { child.style.markAll() }
    }
    // CSS Cascading 4 §7.3.2: an explicit inherit follows every change of the parent.
    if oldRevision != node.style.revision {
        for child in node.flatChildren where child.style.dependencies.contains(.parent) { child.style.markAll() }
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

    var newStyle: [String: String] = [:]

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
            applyDocumentRules(to: &newStyle, cascade: cascade, snapshot: snapshot, index: index)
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

    let usesVariables: Bool = profiler.measure("style.apply.variables", {
        let inherited: CustomProperties = node.flatParent?.style.customProperties ?? .none
        guard CustomProperties.usesVariables(newStyle) else {
            node.style.customProperties = inherited
            return false
        }
        let custom: CustomProperties = CustomProperties(declarations: newStyle, inherited: inherited)
        newStyle = custom.substituted(into: newStyle)
        node.style.customProperties = custom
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

        node.style.apply(
            newStyle,
            parent: node.flatParent?.style.computed,
            textDeclarations: textDeclarations,
            document: cascade.document
        )
        if takesFromParent || node.element?.tag == "th" || node.element?.tag == "table" || ListHints.isList(node.element?.tag) { node.style.noteParentDependency() }
    })
}

@MainActor
private func applyDocumentRules(
    to newStyle: inout [String: String],
    cascade: StyleCascade,
    snapshot: StyleSnapshot,
    index: Int
) {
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
    var matchesTrue: Int = 0
    var descendantTrue: Int = 0
    var bodyWrites: Int = 0
    profiler.measure("style.apply.test", {
        for candidate in candidates {
            let (mediaQuery, selector, body) = cascade.rules.document.orderedRules[candidate]
            let isDescendant: Bool = isDescendantRule(selector)
            if isDescendant { descendantCandidates += 1 }
            guard cascade.media.matches(mediaQuery), selector.matches(snapshot, index) else { continue }
            matchesTrue += 1
            if isDescendant { descendantTrue += 1 }
            for (property, value) in body {
                newStyle[property] = value
                bodyWrites += 1
            }
        }
    })
    profiler.count("style.descendantCandidates", by: descendantCandidates)
    profiler.count("style.descendantTrue", by: descendantTrue)
    profiler.count("style.matchesTrue", by: matchesTrue)
    profiler.count("style.bodyWrites", by: bodyWrites)
}
