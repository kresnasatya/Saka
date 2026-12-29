// MARK: - ValidationMessage

// HTML §4.10.21.3 "validationMessage"
extension DOMTree {
    func validationMessage(of id: NodeID) -> String {
        guard isValidated(id) else { return "" }
        let problems: FieldValidity = validity(of: id)
        if problems.contains(.customError) { return customError(of: id) }
        if problems.contains(.badInput) { return "Please enter a valid value." }
        if problems.contains(.valueMissing) { return missingMessage(of: id) }
        if problems.contains(.typeMismatch) {
            return attribute("type", of: id)?.lowercased() == "url" ? "Please enter a web address." : "Please enter an email address."
        }
        if problems.contains(.patternMismatch) {
            let hint: String = attribute("title", of: id) ?? ""
            return "Please match the requested format." + (hint.isEmpty ? "" : " " + hint)
        }
        return limitMessage(of: id, problems)
    }

    private func missingMessage(of id: NodeID) -> String {
        if tag(of: id) == "select" { return "Please select an item in the list." }
        switch tag(of: id) == "input" ? attribute("type", of: id)?.lowercased() : nil {
        case "checkbox": return "Please check this box."
        case "radio": return "Please select one of these options."
        case "file": return "Please select a file."
        default: return "Please fill out this field."
        }
    }

    private func limitMessage(of id: NodeID, _ problems: FieldValidity) -> String {
        if problems.contains(.tooLong) { return "Please use at most \(maximumLength(of: id) ?? 0) characters." }
        if problems.contains(.tooShort) { return "Please use at least \(minimumLength(of: id) ?? 0) characters." }
        if problems.contains(.rangeUnderflow) { return "The value must not be less than \(attribute("min", of: id) ?? "")." }
        if problems.contains(.rangeOverflow) { return "The value must not be more than \(attribute("max", of: id) ?? "")." }
        return problems.contains(.stepMismatch) ? "Please enter a valid value." : ""
    }
}
