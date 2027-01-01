import Testing

@testable import Engine

// MARK: - PageEdit

enum PageEdit: Sendable {
    case attribute(String, of: String, to: String?)
    case className(String, of: String)
    case style(String, of: String, to: String)
    case check(String, Bool)
    case add(String, [String: String] = [:], into: String, before: String? = nil)
    case addText(String, into: String, before: String? = nil)
    case move(String, into: String, before: String? = nil)
    case remove(String)
    case empty(String)
    case text(String, in: String)
    case data(String, of: String)
    case markup(String, in: String)
}

// MARK: - Apply edits

extension LayoutTestPage {
    func apply(_ steps: [[PageEdit]]) {
        for step: [PageEdit] in steps { apply(step) }
    }

    func apply(_ step: [PageEdit]) {
        for edit: PageEdit in step { apply(edit) }
        frame.render()
    }

    func apply(_ edit: PageEdit) {
        switch edit {
        case .attribute(let name, let target, let value): setAttribute(name, value, of: node(target))
        case .className(let value, let target): setAttribute("class", value, of: node(target))
        case .style(let property, let target, let value): frame.changeInlineStyle(of: node(target), { (style: inout InlineStyle) -> Void in style.set(property, value, isImportant: false) })
        case .check(let target, let isChecked): frame.dom.ref(node(target)).element.map({ frame.setChecked(isChecked, of: $0) })
        case .add(let tag, let attributes, let parent, let reference): insert(frame.dom.createElement(tag: tag, attributes: attributes), into: node(parent), before: reference.map({ node($0) }))
        case .addText(let text, let parent, let reference): insert(frame.dom.createText(text), into: node(parent), before: reference.map({ node($0) }))
        case .move(let target, let parent, let reference): insert(node(target), into: node(parent), before: reference.map({ node($0) }))
        case .remove(let target): remove(node(target))
        case .empty(let target): #expect(frame.replaceChildren(of: node(target), with: []) == .done)
        case .text(let text, let target): #expect(frame.replaceChildren(of: node(target), with: [frame.dom.createText(text)]) == .done)
        case .data(let text, let target): setData(text, of: node(target))
        case .markup(let markup, let target): setMarkup(markup, in: node(target), context: frame.dom.tag(of: node(target)))
        }
    }

    func node(_ path: String) -> NodeID {
        let names: [String] = path.split(separator: "/").map({ String($0) })
        return names.dropFirst().reduce(element(named: names[0]), { (current: NodeID, step: String) -> NodeID in
            let children: [NodeID] = frame.dom.children(of: current)
            let found: NodeID? = step == "shadow" ? frame.dom.shadowRoot(of: current) : step == "last" ? children.last : children.first
            guard let found: NodeID else { preconditionFailure("The page has no \(path)") }
            return found
        })
    }

    private func element(named name: String) -> NodeID {
        let elements: [ElementRef] = shadowIncludingTree(frame.nodes).compactMap({ $0.element })
        guard let found: ElementRef = elements.first(where: { $0.attributes["id"] == name }) ?? elements.first(where: { $0.tag == name }) else {
            preconditionFailure("The page has no \(name)")
        }
        return found.id
    }

    func insert(_ node: NodeID, into parent: NodeID, before reference: NodeID? = nil) {
        #expect(frame.insertNodes([node], into: parent, before: reference) == .done)
    }

    func remove(_ node: NodeID) {
        guard let parent: NodeID = frame.dom.parent(of: node) else { preconditionFailure("The node has no parent") }
        #expect(frame.removeNode(node, from: parent) == .done)
    }

    private func setData(_ text: String, of id: NodeID) {
        #expect(frame.dom.isText(id))
        frame.dom.setText(text, of: id)
        let ref: DOMRef = frame.dom.ref(id)
        LayoutInvalidation.textChanged(ref)
        ref.parent.map({ frame.setNeedsStyle($0) })
    }

    private func setMarkup(_ markup: String, in id: NodeID, context: String?) {
        let ref: DOMRef = frame.dom.ref(id)
        let replacesStylesheets: Bool = frame.touchesStylesheets(ref)
        let parsed: DOMTree = HTMLParser(fragment: markup, context: context, isScripting: true).parse()
        let body: NodeID? = parsed.children(of: parsed.root).first(where: { parsed.tag(of: $0) == "body" })
        frame.dom.setChildren([], of: id)
        for child: NodeID in body.map({ parsed.children(of: $0) }) ?? [] { frame.dom.cloneSubtree(parsed, child, into: id) }
        frame.loadNewImages(in: id)
        LayoutInvalidation.childrenChanged(ref)
        frame.markStructureChanged()
        if replacesStylesheets || frame.touchesStylesheets(ref) { frame.reloadStylesheets() }
        frame.syncIframes()
        frame.setNeedsStyle(ref)
    }

    private func setAttribute(_ name: String, _ value: String?, of id: NodeID) {
        if let value: String {
            frame.dom.setAttribute(name, value, of: id)
        } else {
            frame.dom.removeAttribute(name, of: id)
        }
        LayoutInvalidation.attributesChanged(frame.dom.ref(id))
        frame.setNeedsStyleSubtree(frame.dom.ref(id))
    }
}

// MARK: - Shadow trees

extension LayoutTestPage {
    @discardableResult
    func attachShadow(to host: NodeID, mode: DOMFragmentData.Mode = .open, _ markup: String) -> NodeID {
        guard let root: NodeID = frame.attachShadow(to: host, mode: mode) else { preconditionFailure("The host cannot have a shadow tree") }
        setMarkup(markup, in: root, context: frame.dom.tag(of: host))
        return root
    }
}
