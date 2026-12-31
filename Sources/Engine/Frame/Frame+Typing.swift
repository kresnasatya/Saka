import Foundation

// MARK: - Typing

extension Frame {
    enum TextEdit {
        case insert(String)
        case deleteBackward
    }

    // HTML §4.10.22.2 "Implicit submission"
    func enterKey() {
        guard let field: NodeID = focusedElement else { return }
        if dom.isTextArea(field) { return edit(.insert("\n")) }
        guard let form: ElementRef = form(around: dom.ref(field)) else { return }
        let button: ElementRef? = defaultButton(of: form)
        if let button: ElementRef, dom.isDisabledField(button.id) { return }
        requestSubmit(form, by: button)
    }

    func edit(_ edit: TextEdit) {
        guard let field: NodeID = focusedElement else { return }
        if dom.attribute("contenteditable", of: field) != nil {
            editContents(of: field, edit)
        } else if dom.holdsTypedText(field), dom.attribute("readonly", of: field) == nil {
            editValue(of: field, edit)
        }
    }

    private func editValue(of field: NodeID, _ edit: TextEdit) {
        let old: String = dom.fieldText(of: field)
        let new: String = Self.edited(old, edit)
        guard new != old else { return }
        if case .insert = edit, let limit: Int = dom.maximumLength(of: field), new.utf16.count > limit { return }
        if dom.isTextArea(field) {
            dom.noteValueChange(of: field, isByUser: true)
            setTextAreaValue(new, of: field)
            dom.setScrollOffset(.greatestFiniteMagnitude, of: field)
        } else {
            dom.noteValueChange(of: field, isByUser: true)
            dom.setAttribute("value", new, of: field)
        }
        setNeedsStyle(dom.ref(field))
        js.dispatchTyping(in: dom.ref(field))
    }

    private static func edited(_ text: String, _ edit: TextEdit) -> String {
        switch edit {
        case .insert(let added): return text + added
        case .deleteBackward: return String(text.dropLast())
        }
    }

    func setTextAreaValue(_ value: String, of field: NodeID) {
        let ref: DOMRef = dom.ref(field)
        let isFirstChange: Bool = !dom.hasChangedValue(field)
        dom.setTextAreaValue(value, of: field)
        if isFirstChange { noteShadowTree() }
        LayoutInvalidation.childrenChanged(ref)
        markStructureChanged()
        setNeedsStyleSubtree(ref)
    }

    private func editContents(of element: NodeID, _ edit: TextEdit) {
        let ref: DOMRef = dom.ref(element)
        let last: TextRef? = treeToList(ref).compactMap({ $0.text }).last
        switch edit {
        case .insert(let added):
            guard let last: TextRef else {
                dom.append(dom.createText(added), to: element)
                LayoutInvalidation.childrenChanged(ref)
                break
            }
            last.append(added)
        case .deleteBackward:
            guard let last: TextRef, !last.text.isEmpty else { return }
            last.setText(String(last.text.dropLast()))
        }
        setNeedsStyle(ref)
        js.dispatchTyping(in: ref)
    }
}
