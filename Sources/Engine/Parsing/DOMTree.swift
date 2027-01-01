import Foundation

final class DOMTree {
    private var store: DOMNodeStore
    var side: DOMSideTables
    var links: DOMLinks
    var layout: PageLayout?

    init() {
        self.store = DOMNodeStore(root: DOMNode(
            kind: .element(ElementData(tag: "html", attributes: [:])),
            base: DOMBase()
        ))
        self.side = DOMSideTables()
        self.links = DOMLinks(id: .make())
        self.layout = nil
    }

    // MARK: - Reads

    var id: DocumentID { links.id }

    var root: NodeID { NodeID(raw: 0) }

    @MainActor
    func setTab(_ tab: TabContent?) {
        links.owner = DOMOwner(tab: tab)
    }

    func setPageDoctype(_ doctype: NodeID?) {
        links.documents.pageDoctype = doctype
    }

    var revision: UInt64 { store.revision }

    var treeRevision: UInt64 { links.treeRevision }

    func node(_ id: NodeID) -> DOMNode? {
        return store[id]
    }

    func contains(_ id: NodeID) -> Bool {
        return store.contains(id)
    }

    func forEachNode(_ body: (NodeID) -> Void) {
        for index in 0..<store.count {
            let id: NodeID = NodeID(raw: UInt32(index))
            if store.contains(id) { body(id) }
        }
    }

    func changeRevision(of id: NodeID) -> UInt64 {
        return store.changeRevision(of: id)
    }

    func styleRevision(of id: NodeID) -> UInt64 {
        return store[style: id].revision
    }

    var styleEpoch: UInt64 { store.styleEpoch }

    var nodeCount: Int { store.count }

    var liveCount: Int { store.occupancy.count }

    func isElement(_ id: NodeID) -> Bool {
        return store.isElement(id)
    }

    func isText(_ id: NodeID) -> Bool {
        return node(id)?.text != nil
    }

    func isComment(_ id: NodeID) -> Bool {
        return node(id)?.comment != nil
    }

    func fragment(_ id: NodeID) -> DOMFragmentData? {
        return node(id)?.fragment
    }

    func doctype(_ id: NodeID) -> DOMDoctypeData? {
        return node(id)?.doctype
    }

    func canHaveChildren(_ id: NodeID) -> Bool {
        return isElement(id) || fragment(id) != nil
    }

    func element(_ id: NodeID) -> ElementData? {
        return node(id)?.element
    }

    func text(_ id: NodeID) -> DOMTextData? {
        return node(id)?.text
    }

    func comment(_ id: NodeID) -> DOMCommentData? {
        return node(id)?.comment
    }

    func tag(of id: NodeID) -> String? {
        return node(id)?.tag
    }

    // HTML §13.2.6.5: what is inside SVG or MathML is not HTML, except inside a foreignObject.
    func foreignRoot(around id: NodeID) -> String? {
        guard var tag: String = tag(of: id) else { return nil }
        var current: NodeID = id
        while !TagCategory.foreignRoots.contains(tag) {
            guard let parent: NodeID = parent(of: current), let parentTag: String = self.tag(of: parent), parentTag != "foreignobject" else { return nil }
            current = parent
            tag = parentTag
        }
        return tag
    }

    func parent(of id: NodeID) -> NodeID? {
        return node(id)?.base.parent
    }

    func children(of id: NodeID) -> [NodeID] {
        return node(id)?.base.children ?? []
    }

    func previousSibling(of id: NodeID) -> NodeID? {
        return sibling(of: id, offset: -1)
    }

    func nextSibling(of id: NodeID) -> NodeID? {
        return sibling(of: id, offset: 1)
    }

    private func sibling(of id: NodeID, offset: Int) -> NodeID? {
        guard let parent: NodeID = parent(of: id) else { return nil }
        let siblings: [NodeID] = children(of: parent)
        guard let index: Int = siblings.firstIndex(of: id) else { return nil }
        let target: Int = index + offset
        return siblings.indices.contains(target) ? siblings[target] : nil
    }

    func attributes(of id: NodeID) -> [String: String]? {
        return node(id)?.element?.attributes
    }

    func attribute(_ name: String, of id: NodeID) -> String? {
        return node(id)?.element?.attributes[name]
    }

    func nonce(of id: NodeID) -> String {
        guard let element: ElementData = element(id) else { return "" }
        return element.slots.nonce ?? element.attributes["nonce"] ?? ""
    }

    // DOM §4.4 "list of elements with qualified name": Saka's parser and createElement
    // store every tag in lowercase.
    func descendants(of id: NodeID, tag: String) -> [NodeID] {
        let wanted: String = tag.lowercased()
        var found: [NodeID] = []
        var pending: [NodeID] = children(of: id).reversed()
        while let candidate: NodeID = pending.popLast() {
            guard let element: ElementData = element(candidate) else { continue }
            if wanted == "*" || element.tag == wanted { found.append(candidate) }
            pending.append(contentsOf: children(of: candidate).reversed())
        }
        return found
    }

    func isChecked(_ id: NodeID) -> Bool {
        return node(id)?.element?.isChecked ?? false
    }

    subscript(style id: NodeID) -> StyleFields {
        _read { yield store[style: id] }
        _modify { yield &store[style: id] }
    }

    subscript(marks id: NodeID) -> StyleMarks {
        _read { yield store[marks: id] }
        _modify { yield &store[marks: id] }
    }

    func apply(_ declarations: [String: String], parent: ComputedStyle? = nil, for id: NodeID) {
        store.apply(declarations, parent: parent, for: id)
    }

    func set(_ value: AnimatedValue, for property: StyleProperty, of id: NodeID) {
        store.set(value, for: property, of: id)
    }

    func mutateStyle(of id: NodeID, _ body: (inout ComputedStyle) -> Void) {
        store.mutateStyle(of: id, body)
    }

    var styleColumn: [StyleFields] { store.styleColumn }

    func takeStyleColumnCopies() -> Int {
        return store.takeStyleColumnCopies()
    }

    func takeStyleMarks() -> [StyleMarks] {
        return store.takeStyleMarks()
    }

    func styleInput(snapshot: StyleSnapshot, cascade: StyleCascade) -> StyleInput {
        return StyleInput(snapshot: snapshot, styles: styleColumn, marks: store.takeStyleMarks(), cascade: cascade)
    }

    func install(_ result: consuming StyleResult) {
        store.install(result)
    }

    func flags(of id: NodeID) -> DOMFlags {
        return node(id)?.base.flags ?? DOMFlags()
    }

    func animations(of id: NodeID) -> [AnimationKey: StyleAnimation] {
        return side.index.animations[id]
    }

    // MARK: - Shadow trees

    func shadowRoot(of id: NodeID) -> NodeID? {
        return element(id)?.slots.shadowRoot
    }

    func shadowRoot(around id: NodeID) -> NodeID? {
        let top: NodeID = nodeTreeRoot(of: id)
        return fragment(top)?.host == nil ? nil : top
    }

    private func nodeTreeRoot(of id: NodeID) -> NodeID {
        var top: NodeID = id
        while let parent: NodeID = parent(of: top) { top = parent }
        return top
    }

    // DOM §4.4 "compareDocumentPosition()": where the other node is, seen from the first.
    func position(of other: NodeID, from id: NodeID) -> Int {
        guard nodeTreeRoot(of: id) == nodeTreeRoot(of: other) else { return 0x21 | (other.raw < id.raw ? 0x02 : 0x04) }
        if isInclusiveAncestor(other, of: id) { return 0x0A }
        if isInclusiveAncestor(id, of: other) { return 0x14 }
        return treeIndexPath(of: other).lexicographicallyPrecedes(treeIndexPath(of: id)) ? 0x02 : 0x04
    }

    // DOM §4.4 "clone a node": a shadow root is not copied.
    func clone(_ id: NodeID, isDeep: Bool) -> NodeID? {
        let holder: NodeID = createFragment(DOMFragmentData(host: nil, mode: .open, isDocument: isDocument(id)))
        if !isDocument(id) { links.documents.setOwner(ownerDocument(of: id), of: holder) }
        if isDeep || !canHaveChildren(id) {
            cloneSubtree(self, id, into: holder)
        } else if let element: ElementData = element(id) {
            let copy: NodeID = createElement(tag: element.tag, list: element.list)
            copyFieldState(of: id, in: self, to: copy)
            append(copy, to: holder)
        }
        if fragment(id) != nil { return holder }
        guard let copy: NodeID = children(of: holder).first else { return nil }
        remove(copy, from: holder)
        return copy
    }

    // DOM §4.9 "attach a shadow root"
    func attachShadow(to host: NodeID, mode: DOMFragmentData.Mode) -> NodeID? {
        guard isElement(host), shadowRoot(of: host) == nil else { return nil }
        let root: NodeID = createFragment(DOMFragmentData(host: host, mode: mode))
        mutate(host) { node in
            guard case .element(var data) = node.kind else { return }
            data.slots.shadowRoot = root
            node.kind = .element(data)
        }
        return root
    }

    // CSS Shadow 1 §4.1: a shadow tree is shown in place of the children of its host.
    func flatChildren(of id: NodeID) -> [NodeID] {
        return children(of: shadowRoot(of: id) ?? id)
    }

    func flatParent(of id: NodeID) -> NodeID? {
        guard let node: DOMNode = node(id) else { return nil }
        guard let parent: NodeID = node.base.parent else { return node.fragment?.host }
        return fragment(parent)?.host ?? parent
    }

    private func shadowIncludingParent(of id: NodeID) -> NodeID? {
        guard let node: DOMNode = node(id) else { return nil }
        return node.base.parent ?? node.fragment?.host
    }

    private func hostIncludingParent(of id: NodeID) -> NodeID? {
        return shadowIncludingParent(of: id) ?? fragment(id)?.template
    }

    func holdingRoot(of id: NodeID) -> NodeID {
        var top: NodeID = id
        while let parent: NodeID = hostIncludingParent(of: top) { top = parent }
        return top
    }

    // MARK: - Ancestors

    // DOM §4.8 "shadow-including root"
    func treeRoot(of id: NodeID) -> NodeID {
        var top: NodeID = id
        while let parent: NodeID = shadowIncludingParent(of: top) { top = parent }
        return top
    }

    // DOM §4.2.2 "connected"
    func isConnected(_ id: NodeID) -> Bool {
        return treeRoot(of: id) == root
    }

    // DOM §4.7 "host-including inclusive ancestor", also across the host of a shadow root.
    func isInclusiveAncestor(_ ancestor: NodeID, of id: NodeID) -> Bool {
        var current: NodeID? = id
        while let candidate = current {
            if candidate == ancestor { return true }
            current = hostIncludingParent(of: candidate)
        }
        return false
    }

    // DOM §4.8 "shadow-including tree order": a shadow root comes before the children of its host.
    func treeIndexPath(of id: NodeID) -> [Int] {
        var path: [Int] = []
        var current: NodeID = id
        while let parent: NodeID = shadowIncludingParent(of: current) {
            path.append(children(of: parent).firstIndex(of: current) ?? -1)
            current = parent
        }
        path.reverse()
        return path
    }

    private func inTreeOrder(_ ids: [NodeID]) -> [NodeID] {
        guard ids.count > 1 else { return ids }
        return ids.map({ (id: $0, path: treeIndexPath(of: $0)) })
            .sorted(by: { $0.path.lexicographicallyPrecedes($1.path) })
            .map({ $0.id })
    }

    // MARK: - Lookup

    var animatedNodes: [NodeID] {
        return inTreeOrder(side.index.animations.nodes.filter({ isConnected($0) }))
    }

    func nodes(animating property: StyleProperty) -> Set<NodeID> {
        return side.index.animations.nodes(animating: property)
    }

    func animates(_ property: StyleProperty, _ id: NodeID) -> Bool {
        return side.index.animations.animates(property, id)
    }

    // DOM §4.2.4: the first element in tree order among the descendants of the scope.
    func element(withID name: String, in scope: NodeID) -> NodeID? {
        return inTreeOrder(side.index.holders(of: name).filter({ isDescendant($0, of: scope) })).first
    }

    private func isDescendant(_ id: NodeID, of ancestor: NodeID) -> Bool {
        var current: NodeID? = parent(of: id)
        while let candidate: NodeID = current {
            if candidate == ancestor { return true }
            current = parent(of: candidate)
        }
        return false
    }

    // MARK: - Create

    func createElement(tag: String, attributes: [String: String]) -> NodeID {
        return createElement(tag: tag, list: AttributeList(attributes))
    }

    func createElement(tag: String, list: AttributeList) -> NodeID {
        let id: NodeID = store.add(
            DOMNode(
                kind: .element(ElementData(tag: tag, list: list)),
                base: DOMBase()
            )
        )
        side.index.rename(id, from: nil, to: list.values["id"])
        if tag == "iframe" {
            side.index.addIframe(id)
        }
        if tag == "template" { addTemplateContents(to: id) }
        return id
    }

    private func addTemplateContents(to template: NodeID) {
        if links.documents.ofTemplates == nil { links.documents.ofTemplates = createDocument() }
        let contents: NodeID = createFragment(DOMFragmentData(host: nil, mode: .open, template: template))
        mutate(template) { node in
            guard case .element(var data) = node.kind else { return }
            data.slots.templateContents = contents
            node.kind = .element(data)
        }
    }

    func createText(_ text: String) -> NodeID {
        return store.add(
            DOMNode(kind: .text(DOMTextData(text: text)), base: DOMBase())
        )
    }

    func createComment(_ data: String) -> NodeID {
        return store.add(
            DOMNode(kind: .comment(DOMCommentData(data: data)), base: DOMBase())
        )
    }

    func createFragment(_ data: DOMFragmentData) -> NodeID {
        return store.add(DOMNode(kind: .fragment(data), base: DOMBase()))
    }

    func createDoctype(_ data: DOMDoctypeData) -> NodeID {
        return store.add(DOMNode(kind: .doctype(data), base: DOMBase()))
    }

    // MARK: - Release

    var isReleaseDue: Bool { store.occupancy.count > store.occupancy.limit }

    func scheduleNextRelease() {
        store.scheduleNextRelease()
    }

    func reuseRestedNodes() {
        store.reuseRested()
    }

    func release(keeping held: [NodeID]) -> [NodeID] {
        var isKept: [Bool] = Array(repeating: false, count: store.count)
        for node in [root] + [links.documents.pageDoctype, links.documents.ofTemplates].compactMap({ $0 }) + held where contains(node) {
            var pending: [NodeID] = [holdingRoot(of: node)]
            while let id: NodeID = pending.popLast() {
                guard !isKept[Int(id.raw)] else { continue }
                isKept[Int(id.raw)] = true
                pending.append(contentsOf: children(of: id))
                shadowRoot(of: id).map({ pending.append($0) })
                templateContents(of: id).map({ pending.append($0) })
                links.documents.owners[id].map({ pending.append($0) })
            }
        }
        var freed: [NodeID] = []
        forEachNode({ if !isKept[Int($0.raw)] { freed.append($0) } })
        for id in freed {
            side.index.rename(id, from: attribute("id", of: id), to: nil)
            store.free(id)
        }
        side.forget(freed)
        links.documents.forget(freed)
        store.scheduleNextRelease()
        return freed
    }

    // MARK: - Structure

    func append(_ child: NodeID, to parent: NodeID) {
        guard child != parent, node(child) != nil, node(parent) != nil,
            !isInclusiveAncestor(child, of: parent)
        else { return }
        detach(child)
        changeChildren(of: parent) { $0.base.children.append(child) }
        setParent(parent, of: child)
    }

    // DOM §4.2.3 "ensure pre-insert validity"
    func insert(_ child: NodeID, before reference: NodeID, in parent: NodeID) {
        guard child != reference, child != parent, node(child) != nil, node(parent) != nil,
            self.parent(of: reference) == parent, !isInclusiveAncestor(child, of: parent)
        else { return }
        detach(child)
        guard let index: Int = children(of: parent).firstIndex(of: reference) else { return }
        changeChildren(of: parent) { $0.base.children.insert(child, at: index) }
        setParent(parent, of: child)
    }

    @discardableResult
    func remove(_ child: NodeID, from parent: NodeID) -> Bool {
        guard let index: Int = children(of: parent).firstIndex(of: child) else { return false }
        let document: NodeID? = ownerDocument(of: parent)
        changeChildren(of: parent) { $0.base.children.remove(at: index) }
        setParent(nil, of: child)
        links.documents.setOwner(document, of: child)
        return true
    }

    func reparent(_ child: NodeID, to parent: NodeID) {
        append(child, to: parent)
    }

    func setChildren(_ children: [NodeID], of parent: NodeID) {
        guard node(parent) != nil else { return }
        let document: NodeID? = ownerDocument(of: parent)
        for child in self.children(of: parent) {
            setParent(nil, of: child)
            links.documents.setOwner(document, of: child)
        }
        var kept: [NodeID] = []
        kept.reserveCapacity(children.count)
        for child in children {
            guard child != parent, node(child) != nil,
                !isInclusiveAncestor(child, of: parent)
            else { continue }
            detach(child)
            if !kept.contains(child) { kept.append(child) }
        }
        changeChildren(of: parent) { $0.base.children = kept }
        for child in kept { setParent(parent, of: child) }
    }

    private func setParent(_ parent: NodeID?, of child: NodeID) {
        mutate(child) { $0.base.parent = parent }
        links.documents.setOwner(nil, of: child)
    }

    private func changeChildren(of parent: NodeID, _ change: (inout DOMNode) -> Void) {
        mutate(parent, change)
        links.treeRevision &+= 1
        optionListChanged(at: parent)
        if let host: NodeID = fragment(parent)?.host { mutate(host) { _ in } }
    }

    private func detach(_ child: NodeID) {
        guard let old = parent(of: child) else { return }
        changeChildren(of: old) { $0.base.children.removeAll(where: { $0 == child }) }
        mutate(child) { $0.base.parent = nil }
    }

    // MARK: - Payload

    func setAttributes(_ attributes: [String: String], of id: NodeID) {
        changeAttributes(of: id) { $0.list.replace(with: attributes) }
    }

    func setAttributeList(_ list: AttributeList, of id: NodeID) {
        changeAttributes(of: id) { $0.list = list }
    }

    func setAttribute(_ name: String, _ value: String, of id: NodeID) {
        changeAttributes(of: id) { data in
            data.list.set(name, value)
            if name == "nonce" { data.slots.nonce = nil }
        }
    }

    func removeAttribute(_ name: String, of id: NodeID) {
        changeAttributes(of: id) { data in
            data.list.remove(name)
            if name == "nonce" { data.slots.nonce = nil }
        }
    }

    private func changeAttributes(of id: NodeID, _ change: (inout ElementData) -> Void) {
        let old: String? = attribute("id", of: id)
        mutate(id) { node in
            guard case .element(var data) = node.kind else { return }
            change(&data)
            node.kind = .element(data)
        }
        side.index.rename(id, from: old, to: attribute("id", of: id))
    }

    func setNonce(_ nonce: String, of id: NodeID) {
        mutate(id) { node in
            guard case .element(var data) = node.kind else { return }
            data.slots.nonce = nonce
            node.kind = .element(data)
        }
    }

    func setVisitedLink(_ isVisited: Bool, of id: NodeID) {
        side.index.setVisited(isVisited, id)
    }

    func isVisitedLink(_ id: NodeID) -> Bool {
        return side.index.isVisited(id)
    }

    func setText(_ text: String, of id: NodeID) {
        mutate(id) { node in
            guard case .text(var data) = node.kind else { return }
            data.text = text
            node.kind = .text(data)
        }
    }

    func appendText(_ suffix: String, to id: NodeID) {
        mutate(id) { node in
            guard case .text(var data) = node.kind else { return }
            data.text += suffix
            node.kind = .text(data)
        }
    }

    func setCommentData(_ value: String, of id: NodeID) {
        mutate(id) { node in
            guard case .comment(var data) = node.kind else { return }
            data.data = value
            node.kind = .comment(data)
        }
    }

    func setCheckedness(_ checked: Bool?, of id: NodeID) {
        mutate(id) { node in
            guard case .element(var data) = node.kind else { return }
            data.checkedness = checked
            node.kind = .element(data)
        }
    }

    // MARK: - State

    func setFlag(_ keyPath: WritableKeyPath<InteractionFlags, Bool>, _ value: Bool, of id: NodeID) {
        mutate(id) { $0.base.flags.interaction[keyPath: keyPath] = value }
    }

    func setValidity(_ isValid: Bool?, of id: NodeID) {
        mutate(id) { $0.base.flags.isValid = isValid }
    }

    func setSatisfiedHas(_ satisfied: Set<Int>, of id: NodeID) {
        mutate(id) { $0.base.flags.satisfiedHas = satisfied }
    }

    func setAnimations(_ animations: [AnimationKey: StyleAnimation], of id: NodeID) {
        guard contains(id) else { return }
        side.index.animations.set(animations, of: id)
    }

    func addAnimation(_ animation: StyleAnimation, key: AnimationKey, of id: NodeID) -> Bool {
        guard contains(id) else { return false }
        return side.index.animations.add(animation, key: key, to: id)
    }

    func beginAnimations(at time: TimeInterval) {
        side.index.animations.begin(at: time)
    }

    func advanceAnimation(_ key: AnimationKey, of id: NodeID, to time: TimeInterval) -> AnimatedValue? {
        return side.index.animations.advance(key, of: id, to: time)
    }

    @discardableResult
    func removeAnimation(_ key: AnimationKey, from id: NodeID) -> StyleAnimation? {
        return side.index.animations.remove(key, from: id)
    }

    // MARK: - Layout

    func ref(_ id: NodeID) -> DOMRef {
        return DOMRef(id: id, dom: self)
    }

    func cloneSubtree(_ source: DOMTree, _ sourceID: NodeID, into parent: NodeID) {
        guard let node: DOMNode = source.node(sourceID) else { return }
        switch node.kind {
        case .element(let data):
            let id: NodeID = createElement(tag: data.tag, list: data.list)
            copyFieldState(of: sourceID, in: source, to: id)
            append(id, to: parent)
            for child in source.children(of: sourceID) {
                cloneSubtree(source, child, into: id)
            }
            guard let contents: NodeID = data.slots.templateContents, let copy: NodeID = templateContents(of: id) else { return }
            for child in source.children(of: contents) {
                cloneSubtree(source, child, into: copy)
            }
        case .text(let data):
            append(createText(data.text), to: parent)
        case .comment(let data):
            append(createComment(data.data), to: parent)
        case .doctype(let data):
            append(createDoctype(data), to: parent)
        case .fragment:
            for child in source.children(of: sourceID) {
                cloneSubtree(source, child, into: parent)
            }
        }
    }

    // MARK: - Mutation helper

    private func mutate(_ id: NodeID, _ body: (inout DOMNode) -> Void) {
        store.mutate(id, body)
    }
}
