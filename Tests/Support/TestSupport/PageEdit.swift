import Testing

@testable import Engine

// MARK: - PageEdit

enum PageEdit: Sendable {
    case attribute(String, of: String, to: String?)
    case className(String, of: String)
    case check(String, Bool)
    case add(String, [String: String] = [:], into: String, before: String? = nil)
    case addText(String, into: String, before: String? = nil)
    case move(String, into: String, before: String? = nil)
    case remove(String)
    case empty(String)
}

// MARK: - Apply edits

extension LayoutTestPage {
    func apply(_ steps: [[PageEdit]]) {
        for step: [PageEdit] in steps {
            for edit: PageEdit in step { apply(edit) }
            frame.render()
        }
    }

    func apply(_ edit: PageEdit) {
        switch edit {
        case .attribute(let name, let target, let value): setAttribute(name, value, of: node(target))
        case .className(let value, let target): setAttribute("class", value, of: node(target))
        case .check(let target, let isChecked): frame.dom.ref(node(target)).element.map({ frame.setChecked(isChecked, of: $0) })
        case .add(let tag, let attributes, let parent, let reference): insert(frame.dom.createElement(tag: tag, attributes: attributes), into: node(parent), before: reference.map({ node($0) }))
        case .addText(let text, let parent, let reference): insert(frame.dom.createText(text), into: node(parent), before: reference.map({ node($0) }))
        case .move(let target, let parent, let reference): insert(node(target), into: node(parent), before: reference.map({ node($0) }))
        case .remove(let target): remove(node(target))
        case .empty(let target): #expect(frame.replaceChildren(of: node(target), with: []) == .done)
        }
    }

    // The element with this ID, in a shadow tree too, or else the first with this tag.
    func node(_ name: String) -> NodeID {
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
        let parsed: DOMTree = HTMLParser(fragment: markup, context: frame.dom.tag(of: host), isScripting: true).parse()
        let body: NodeID? = parsed.children(of: parsed.root).first(where: { parsed.tag(of: $0) == "body" })
        for child: NodeID in body.map({ parsed.children(of: $0) }) ?? [] { frame.dom.cloneSubtree(parsed, child, into: root) }
        LayoutInvalidation.childrenChanged(frame.dom.ref(root))
        frame.markStructureChanged()
        frame.reloadStylesheets()
        frame.setNeedsStyle(frame.dom.ref(root))
        return root
    }
}
