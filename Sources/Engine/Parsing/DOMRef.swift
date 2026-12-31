import Foundation

@MainActor
struct DOMRef {
    let id: NodeID
    let dom: DOMTree
}

extension DOMRef {
    var key: NodeKey { NodeKey(document: dom.id, node: id) }

    var node: DOMNode? { dom.node(id) }

    var style: StyleFields {
        _read { yield dom[style: id] }
        nonmutating _modify { yield &dom[style: id] }
    }

    var animations: [AnimationKey: StyleAnimation] {
        get { dom.animations(of: id) }
        nonmutating set { dom.setAnimations(newValue, of: id) }
    }

    func animates(_ property: StyleProperty) -> Bool { dom.animates(property, id) }

    var isFocused: Bool { dom.flags(of: id).interaction.isFocused }

    var isFocusVisible: Bool { dom.flags(of: id).interaction.isFocusVisible }

    var isHovered: Bool { dom.flags(of: id).interaction.isHovered }

    var satisfiedHas: Set<Int> {
        get { dom.flags(of: id).satisfiedHas }
        nonmutating set { dom.setSatisfiedHas(newValue, of: id) }
    }

    var inheritedStyleOwner: DOMRef {
        if dom.isText(id), let flatParent { return flatParent }
        return self
    }

    var layoutID: LayoutID? {
        return dom.layout?.tree.primaryLayout(for: id)
    }

    var parent: DOMRef? {
        guard let parent: NodeID = dom.parent(of: id) else { return nil }
        return DOMRef(id: parent, dom: dom)
    }

    var children: [DOMRef] {
        return dom.children(of: id).map({ DOMRef(id: $0, dom: dom) })
    }

    var flatParent: DOMRef? {
        return dom.flatParent(of: id).map({ DOMRef(id: $0, dom: dom) })
    }

    var flatChildren: [DOMRef] {
        return dom.flatChildren(of: id).map({ DOMRef(id: $0, dom: dom) })
    }

    var shadowRoot: DOMRef? {
        return dom.shadowRoot(of: id).map({ DOMRef(id: $0, dom: dom) })
    }

    var element: ElementRef? {
        return dom.isElement(id) ? ElementRef(ref: self) : nil
    }

    var text: TextRef? {
        return dom.isText(id) ? TextRef(ref: self) : nil
    }

    var description: String {
        if let element: ElementData = dom.element(id) {
            return "<\(element.tag)>"
        }
        if let text: DOMTextData = dom.text(id) {
            return "\"\(text.text)\""
        }
        if let comment: DOMCommentData = dom.comment(id) {
            return "<!--\(comment.data)-->"
        }
        if dom.fragment(id) != nil {
            return "#fragment"
        }
        return "<missing>"
    }
}
