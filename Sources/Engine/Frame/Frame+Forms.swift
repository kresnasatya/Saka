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
            tab?.load(action, payload: String(entries.dropFirst()), in: self, by: initiator)
        } else {
            let address: Substring = action.toString().prefix(while: { $0 != "?" && $0 != "#" })
            tab?.load(WebURL("\(address)\(entries)"), in: self, by: initiator)
        }
    }

    // HTML §4.10.22.2 "default button"
    func defaultButton(of form: ElementRef) -> ElementRef? {
        return treeToList(form.ref).compactMap({ $0.element }).first(where: { (field: ElementRef) -> Bool in
            let type: String? = field.attributes["type"]?.lowercased()
            let submits: Bool = field.tag == "button" ? !["button", "reset"].contains(type) : field.tag == "input" && ["submit", "image"].contains(type)
            return submits && self.form(around: field.ref)?.id == form.id
        })
    }

    func form(around node: DOMRef) -> ElementRef? {
        return sequence(first: node, next: { $0.parent }).lazy.compactMap({ $0.element }).first(where: { $0.tag == "form" })
    }
}
