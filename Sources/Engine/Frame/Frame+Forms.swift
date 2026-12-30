// MARK: - Frame forms

extension Frame {
    // HTML §4.10.22.3, the part before the submit event
    func requestSubmit(_ form: ElementRef, by submitter: ElementRef?) {
        if js.dispatchSubmit(form.ref, submitter: submitter?.ref) { return }
        submit(form, by: submitter)
    }

    // HTML §4.10.22.3 "Form submission algorithm"
    func submit(_ form: ElementRef, by submitter: ElementRef?) {
        let method: String? = form.attributes["method"]?.lowercased()
        guard method != "dialog", dom.isConnected(form.id), let page: WebURL = baseURL else { return }
        let entries: String = js.submittedEntries(of: form.ref, submitter: submitter?.ref)
        guard !entries.isEmpty, dom.isConnected(form.id) else { return }
        let action: WebURL = page.resolve(form.attributes["action"].flatMap({ $0.isEmpty ? nil : $0 }) ?? url?.toString() ?? "")
        if method == "post" {
            tab?.load(action, payload: String(entries.dropFirst()), in: self, by: navigationSource)
        } else {
            let address: Substring = action.toString().prefix(while: { $0 != "?" && $0 != "#" })
            tab?.load(WebURL("\(address)\(entries)"), in: self, by: navigationSource)
        }
    }

    // HTML §4.10.22.2 "default button"
    func defaultButton(of form: ElementRef) -> ElementRef? {
        return dom.fields(of: form.id).compactMap({ dom.ref($0).element }).first(where: { (field: ElementRef) -> Bool in
            let type: String? = field.attributes["type"]?.lowercased()
            let submits: Bool = field.tag == "button" ? !["button", "reset"].contains(type) : field.tag == "input" && ["submit", "image"].contains(type)
            return submits
        })
    }

    func form(around node: DOMRef) -> ElementRef? {
        return node.dom.form(of: node.id).flatMap({ node.dom.ref($0).element })
    }

    // HTML §4.10.21.2 "interactively validate the constraints": the field gets the focus and is scrolled to.
    func showInvalidField(_ id: NodeID) {
        guard dom.isConnected(id) else { return }
        if isFocusable(dom.ref(id)) { focusElement(dom.ref(id).element, showRing: true) }
        scrollIntoView(id, ScrollIntoView(alignment: .nearest, isSmooth: false, stopsAtNearest: false))
    }
}
