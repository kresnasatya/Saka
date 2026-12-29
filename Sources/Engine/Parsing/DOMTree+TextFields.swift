// MARK: - Fields that hold text

extension DOMTree {
    // HTML §4.10.5: the other types show no text that the user can change.
    static let typesWithoutText: Set<String> = [
        "button", "checkbox", "color", "file", "hidden", "image", "radio", "range", "reset", "submit",
    ]

    // HTML §4.10.5.1.7 to §4.10.5.1.13
    static let typesWithNumbers: Set<String> = ["date", "datetime-local", "month", "number", "range", "time", "week"]

    func isTextArea(_ id: NodeID) -> Bool {
        return tag(of: id) == "textarea"
    }

    func holdsTypedText(_ id: NodeID) -> Bool {
        if isTextArea(id) { return true }
        return tag(of: id) == "input" && !Self.typesWithoutText.contains(attribute("type", of: id)?.lowercased() ?? "text")
    }

    func fieldText(of id: NodeID) -> String {
        return isTextArea(id) ? textAreaValue(of: id) : attribute("value", of: id) ?? ""
    }

    // HTML §4.10.19.3 and §4.10.5.3.1: the length counts UTF-16 units.
    func maximumLength(of id: NodeID) -> Int? {
        return takesLengthLimits(id) ? HTMLNumber.nonNegativeInteger(attribute("maxlength", of: id)) : nil
    }

    // HTML §4.10.19.4
    func minimumLength(of id: NodeID) -> Int? {
        return takesLengthLimits(id) ? HTMLNumber.nonNegativeInteger(attribute("minlength", of: id)) : nil
    }

    private func takesLengthLimits(_ id: NodeID) -> Bool {
        if isTextArea(id) { return true }
        guard tag(of: id) == "input" else { return false }
        return !Self.typesWithoutText.union(Self.typesWithNumbers).contains(attribute("type", of: id)?.lowercased() ?? "text")
    }

    // MARK: - Text areas

    // HTML §4.10.11: until a script or the user changes the value, it is the text in the element. From then on
    // Saka keeps it in a shadow tree that no script can reach, which is also what is shown.
    func textAreaValue(of id: NodeID) -> String {
        let text: String
        if let root: NodeID = shadowRoot(of: id) {
            text = children(of: root).first.flatMap({ self.text($0)?.text }) ?? ""
        } else {
            text = children(of: id).compactMap({ self.text($0)?.text }).joined()
        }
        return Self.withLineFeeds(text)
    }

    func hasChangedValue(_ id: NodeID) -> Bool {
        return isTextArea(id) && shadowRoot(of: id) != nil
    }

    func setTextAreaValue(_ value: String, of id: NodeID) {
        guard isTextArea(id), let root: NodeID = shadowRoot(of: id) ?? attachShadow(to: id, mode: .closed) else { return }
        let text: String = Self.withLineFeeds(value)
        let nodes: [NodeID] = children(of: root)
        // CSS Text 3 §4.1.2: a line break at the end makes no line of its own, but the user goes on typing there.
        let endsInBreak: Bool = text.hasSuffix("\n")
        guard let first: NodeID = nodes.first, (nodes.count == 2) == endsInBreak else {
            setChildren([createText(text)] + (endsInBreak ? [createElement(tag: "br", attributes: [:])] : []), of: root)
            return
        }
        setText(text, of: first)
    }

    // HTML §4.10.11 "API value"
    private static func withLineFeeds(_ text: String) -> String {
        guard text.utf8.contains(UInt8(ascii: "\r")) else { return text }
        return text.replacing("\r\n", with: "\n").replacing("\r", with: "\n")
    }

    // MARK: - Copies

    // HTML §4.10.5 and §4.10.11, the cloning steps
    func copyFieldState(of id: NodeID, in source: DOMTree, to copy: NodeID) {
        guard let element: ElementData = source.element(id) else { return }
        if element.tag == "input" { setCheckedness(element.checkedness, of: copy) }
        if let change: ValueChange = source.side.embeds.forms.changes[id] { side.embeds.forms.changes[copy] = change }
        if source.hasChangedValue(id) { setTextAreaValue(source.textAreaValue(of: id), of: copy) }
    }
}
