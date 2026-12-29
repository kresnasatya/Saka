import Foundation

// MARK: - Mouse targets

extension Frame {
    // An iframe hands the mouse over to its own page.
    func pointerTarget(at point: Point) -> PointerTarget? {
        guard js != nil, point.x >= 0, point.y >= 0, point.x <= frameWidth, point.y <= frameHeight, let tree: LayoutTree = document else { return nil }
        guard let hit: LayoutHit = tree.hitTest(tree.rootID, x: point.x, y: point.y + scroll) else {
            return PointerTarget(frame: self, node: dom.root, position: point)
        }
        let source: DOMRef = dom.ref(hit.dom)
        if source.element?.tag == "iframe" {
            guard let child: Frame = source.element?.frame, child.loaded, let layoutID: LayoutID = source.layoutID else { return nil }
            let origin: Point = CommittedGeometry.read({ tree.absoluteContentOrigin(layoutID) })
            return child.pointerTarget(at: Point(x: max(0, point.x - origin.x), y: max(0, point.y + scroll - origin.y)))
        }
        guard let node: NodeID = dom.isElement(hit.dom) ? hit.dom : dom.flatParent(of: hit.dom) else { return nil }
        return PointerTarget(frame: self, node: node, position: point)
    }
}

// MARK: - Clicks

extension Frame {
    func click(_ node: NodeID, _ input: MouseInput) {
        for frame: Frame in sequence(first: self, next: { $0.parentFrame }).reversed() { frame.focusElement(nil) }
        noteScrollFocus(node)
        guard dom.contains(node) else { return }
        sendClick(to: dom.ref(node), input, isTrusted: true)
        setNeedsPaint()
        guard input.clickCount == 2, dom.contains(node), !dom.isDisabledField(node) else { return }
        _ = js.dispatchMouse(PageMouseEvent(type: "dblclick", input: input), to: node)
    }

    // HTML §6.5 "click()"
    func clickFromScript(_ node: NodeID) {
        sendClick(to: dom.ref(node), MouseInput(position: .zero, clickCount: 0), isTrusted: false)
    }

    // HTML §4.10.5.4 "legacy-pre-activation behavior": a checkbox or radio button changes before its click event, and back if that is canceled.
    private func sendClick(to source: DOMRef, _ input: MouseInput, isTrusted: Bool) {
        // HTML §4.10.19.5: a disabled field gets no click events.
        guard !dom.isDisabledField(source.id) else { return }
        let field: ElementRef? = source.element.flatMap({ $0.toggle == nil ? nil : $0 })
        let wasChecked: Bool = field?.isChecked ?? false
        let replaced: ElementRef? = field.flatMap({ radioGroup(of: $0).first(where: { $0.isChecked }) })
        if let field { setChecked(field.toggle == .radio || !wasChecked, of: field) }
        let isCanceled: Bool = js.dispatchMouse(PageMouseEvent(type: "click", input: input), to: source.id, isTrusted: isTrusted)
        guard source.dom === dom, dom.contains(source.id) else { return }
        guard let field else {
            if !isCanceled { activate(source, input, isTrusted: isTrusted) }
            return
        }
        if isCanceled {
            setChecked(wasChecked, of: field)
            if let replaced, radioGroup(of: field).contains(where: { $0.id == replaced.id }) { setChecked(true, of: replaced) }
            return
        }
        // HTML §4.10.5.1.15 and §4.10.5.1.16
        guard dom.isConnected(source.id), field.toggle == .checkbox || !wasChecked else { return }
        js.dispatchChange(of: source)
    }

    func setChecked(_ isChecked: Bool, of element: ElementRef) {
        let wasChecked: Bool = element.isChecked
        element.isChecked = isChecked
        if isChecked {
            for other: ElementRef in radioGroup(of: element) where other.isChecked {
                other.isChecked = false
                setNeedsStyle(other.ref)
            }
        }
        guard wasChecked != isChecked else { return }
        setNeedsStyle(element.ref)
    }

    // HTML §4.10.5.1.16 "radio button group": one tree, one form and one name.
    private func radioGroup(of radio: ElementRef) -> [ElementRef] {
        guard radio.toggle == .radio, let name: String = radio.attributes["name"], !name.isEmpty else { return [] }
        let owner: NodeID? = form(around: radio.ref)?.id
        return treeToList(dom.ref(dom.treeRoot(of: radio.id))).compactMap({ $0.element }).filter({ (other: ElementRef) -> Bool in
            other.id != radio.id && other.toggle == .radio && other.attributes["name"] == name && form(around: other.ref)?.id == owner
        })
    }

    private func activate(_ source: DOMRef, _ input: MouseInput, isTrusted: Bool) {
        for node: DOMRef in sequence(first: source, next: { $0.flatParent }) {
            guard let element: ElementRef = node.element else { continue }
            if dom.isDisabledField(element.id) { return }
            if element.tag == "label" { return activateLabel(node, from: source, { sendClick(to: $0, input, isTrusted: isTrusted) }) }
            if activate(element, at: node) { return }
        }
    }

    private func activate(_ element: ElementRef, at node: DOMRef) -> Bool {
        let type: String? = element.attributes["type"]?.lowercased()
        // HTML §4.6.5 "cannot navigate": a link in a document that is not shown leads nowhere.
        if element.tag == "a", let href: String = element.attributes["href"], dom.ownerDocument(of: node.id) == nil {
            follow(href)
        } else if element.tag == "input", ["submit", "image"].contains(type) {
            focusElement(element, showRing: false)
            if let form: ElementRef = form(around: node) { requestSubmit(form, by: element) }
        } else if element.toggle != nil {
            return true
        } else if element.tag == "input" {
            element.attributes["value"] = ""
            focusElement(element, showRing: true)
            setNeedsStyle(node)
        } else if element.tag == "textarea" || element.attributes["contenteditable"] != nil {
            focusElement(element, showRing: true)
        } else if element.tag == "button" {
            focusElement(element, showRing: false)
            // HTML §4.10.6: a button submits its form unless its type says otherwise.
            guard !["button", "reset"].contains(type), let form: ElementRef = form(around: node) else { return false }
            requestSubmit(form, by: element)
        } else {
            return false
        }
        return true
    }

    private func follow(_ href: String) {
        let resolved: WebURL = baseURL.resolve(href)
        if href.hasPrefix("#") {
            tab?.navigateToFragment(resolved, in: self)
        } else {
            tab?.load(resolved, in: self, by: initiator)
        }
    }

    private func activateLabel(_ label: DOMRef, from source: DOMRef, _ click: (DOMRef) -> Void) {
        guard let field: DOMRef = labeledField(of: label), field.id != source.id else { return }
        click(field)
    }

    // HTML §4.10.4: a label names its field with for, or holds it.
    func labeledField(of label: DOMRef) -> DOMRef? {
        let fields: Set<String> = ["input", "button", "select", "textarea"]
        let field: DOMRef?
        if let name: String = label.element?.attributes["for"] {
            let root: DOMRef = dom.ref(dom.treeRoot(of: label.id))
            field = treeToList(root).first(where: { $0.element?.attributes["id"] == name })
        } else {
            field = treeToList(label).first(where: { fields.contains($0.element?.tag ?? "") && $0.element?.attributes["type"]?.lowercased() != "hidden" })
        }
        guard let field, fields.contains(field.element?.tag ?? "") else { return nil }
        return field
    }
}
