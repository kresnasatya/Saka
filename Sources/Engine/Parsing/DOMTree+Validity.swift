import Foundation

// MARK: - Constraint validation

// HTML §4.10.21
extension DOMTree {
    // HTML §4.10.2 "submittable"
    static let submittableTags: Set<String> = ["button", "input", "select", "textarea"]

    func validity(of id: NodeID) -> FieldValidity {
        let problems: FieldValidity
        switch tag(of: id) {
        case "input": problems = inputProblems(of: id)
        case "select": problems = isRequired(id) && lacksChoice(id) ? .valueMissing : []
        case "textarea":
            let text: String = textAreaValue(of: id)
            problems = lengthProblems(of: id, text).union(isMissing(id, text) ? .valueMissing : [])
        default: problems = []
        }
        return customError(of: id).isEmpty ? problems : problems.union(.customError)
    }

    // HTML §4.10.21.1 "candidate for constraint validation"
    func isValidated(_ id: NodeID) -> Bool {
        guard let tag: String = tag(of: id), Self.submittableTags.contains(tag), !isDisabledField(id) else { return false }
        let type: String? = attribute("type", of: id)?.lowercased()
        switch tag {
        case "button": if type == "button" || type == "reset" { return false }
        case "input": if attribute("readonly", of: id) != nil || ["hidden", "reset", "button"].contains(type) { return false }
        case "textarea": if attribute("readonly", of: id) != nil { return false }
        default: break
        }
        return !sequence(first: id, next: { self.parent(of: $0) }).contains(where: { self.tag(of: $0) == "datalist" })
    }

    // HTML §4.10.21.2 "statically validate the constraints"
    func invalidFields(of form: NodeID) -> [NodeID] {
        return fields(of: form).filter({ isValidated($0) && !validity(of: $0).isEmpty })
    }

    // HTML §4.10.5.3.4, §4.10.7 and §4.10.11
    func isRequired(_ id: NodeID) -> Bool {
        return attribute("required", of: id) != nil && FieldValidity.appliesRequired(to: tag(of: id), type: attribute("type", of: id))
    }

    // HTML §4.16.3 ":valid" and ":invalid": a form and a fieldset are as valid as the fields that belong to them.
    func shownValidity() -> [NodeID: Bool] {
        var found: [NodeID: Bool] = [:]
        var invalid: [NodeID] = []
        forEachNode({ (id: NodeID) -> Void in
            if tag(of: id) == "form" || tag(of: id) == "fieldset" {
                found[id] = true
            } else if isValidated(id) {
                found[id] = validity(of: id).isEmpty
                if found[id] == false { invalid.append(id) }
            }
        })
        for field: NodeID in invalid {
            if let form: NodeID = form(of: field) { found[form] = false }
            for around: NodeID in sequence(first: field, next: { self.parent(of: $0) }) where tag(of: around) == "fieldset" { found[around] = false }
        }
        return found
    }

    // MARK: - Values

    func customError(of id: NodeID) -> String {
        return side.embeds.forms.messages[id] ?? ""
    }

    func setCustomError(_ message: String, of id: NodeID) {
        side.embeds.forms.messages[id] = message.isEmpty ? nil : message
    }

    func noteValueChange(of id: NodeID, isByUser: Bool) {
        let old: ValueChange? = side.embeds.forms.changes[id]
        side.embeds.forms.changes[id] = ValueChange(defaultValue: old == nil ? attribute("value", of: id) : old?.defaultValue, isByUser: isByUser)
    }

    private func isChangedByUser(_ id: NodeID) -> Bool {
        return side.embeds.forms.changes[id]?.isByUser ?? false
    }

    // MARK: - Input elements

    private func inputProblems(of id: NodeID) -> FieldValidity {
        let type: String = attribute("type", of: id)?.lowercased() ?? "text"
        let raw: String = attribute("value", of: id) ?? ""
        switch type {
        case "checkbox": return isRequired(id) && !isChecked(id) ? .valueMissing : []
        case "radio": return lacksChoiceInGroup(id) ? .valueMissing : []
        // HTML §4.10.5.1.17: no file can be chosen yet.
        case "file": return isRequired(id) ? .valueMissing : []
        case "button", "color", "hidden", "image", "range", "reset", "submit": return []
        default: break
        }
        if let field: NumericField = NumericField(rawValue: type) { return numberProblems(of: id, field, raw) }
        return textProblems(of: id, type, raw.filter({ !$0.isNewline }))
    }

    private func textProblems(of id: NodeID, _ type: String, _ text: String) -> FieldValidity {
        let isAddress: Bool = type == "email" || type == "url"
        let value: String = isAddress ? String(Substring(text).trimmed()) : text
        var problems: FieldValidity = lengthProblems(of: id, value)
        if isMissing(id, value) { problems.insert(.valueMissing) }
        guard !value.isEmpty else { return problems }
        let isList: Bool = type == "email" && attribute("multiple", of: id) != nil
        if type == "email", !(isList ? EmailAddress.isValidList(value) : EmailAddress.isValid(value)) { problems.insert(.typeMismatch) }
        if type == "url", !URLParts.isAbsolute(value) { problems.insert(.typeMismatch) }
        if let pattern: String = attribute("pattern", of: id) {
            let values: [String] = isList ? value.split(separator: ",", omittingEmptySubsequences: false).map({ String($0.trimmed()) }) : [value]
            if !values.allSatisfy({ links.owner.fieldPattern.matches(pattern, $0) }) { problems.insert(.patternMismatch) }
        }
        return problems
    }

    // HTML §4.10.19.3 and §4.10.19.4: only what the user typed can be too long or too short.
    private func lengthProblems(of id: NodeID, _ value: String) -> FieldValidity {
        guard isChangedByUser(id), !value.isEmpty else { return [] }
        let length: Int = value.utf16.count
        var problems: FieldValidity = []
        if let limit: Int = maximumLength(of: id), length > limit { problems.insert(.tooLong) }
        if let limit: Int = minimumLength(of: id), length < limit { problems.insert(.tooShort) }
        return problems
    }

    // HTML §4.10.5.3.4: a field that the user cannot change does not miss its value.
    private func isMissing(_ id: NodeID, _ value: String) -> Bool {
        return value.isEmpty && isRequired(id) && attribute("readonly", of: id) == nil && !isDisabledField(id)
    }

    // HTML §4.10.5.3.7 and §4.10.5.3.8
    private func numberProblems(of id: NodeID, _ field: NumericField, _ raw: String) -> FieldValidity {
        guard field.holds(raw), let value: Double = field.number(from: raw) else {
            let isBad: Bool = !raw.isEmpty && isChangedByUser(id)
            return (isBad ? FieldValidity.badInput : []).union(isMissing(id, "") ? .valueMissing : [])
        }
        let bound: (String) -> Double? = { (name: String) -> Double? in self.attribute(name, of: id).flatMap({ field.number(from: $0) }) }
        let minimum: Double? = bound("min")
        let maximum: Double? = bound("max")
        var problems: FieldValidity = []
        if let minimum: Double, value < minimum { problems.insert(.rangeUnderflow) }
        if let maximum: Double, value > maximum { problems.insert(.rangeOverflow) }
        if field.isPeriodic, let minimum: Double, let maximum: Double, maximum < minimum {
            problems = value > maximum && value < minimum ? [.rangeUnderflow, .rangeOverflow] : []
        }
        let written: String? = side.embeds.forms.changes[id].map({ $0.defaultValue }) ?? raw
        let base: Double = minimum ?? written.flatMap({ field.number(from: $0) }) ?? field.usualStepBase
        if let step: Double = field.step(attribute("step", of: id)), Self.isOffStep(abs(value - base), step) { problems.insert(.stepMismatch) }
        return problems
    }

    // HTML §4.10.5.3.8 "step mismatch": a distance that is off by a rounding error still counts as a whole step.
    private static func isOffStep(_ distance: Double, _ step: Double) -> Bool {
        let steps: Double = (distance / step).rounded()
        return abs(distance - steps * step) > max(step * 0x1p-24, distance * 0x1p-50)
    }

    // MARK: - Choices

    // HTML §4.10.5.1.16: one required button makes the whole group required.
    private func lacksChoiceInGroup(_ id: NodeID) -> Bool {
        guard !isChecked(id) else { return false }
        let others: [NodeID] = radioGroup(of: id)
        return !others.contains(where: { isChecked($0) }) && ([id] + others).contains(where: { isRequired($0) })
    }

    // HTML §4.10.7 "placeholder label option"
    private func lacksChoice(_ id: NodeID) -> Bool {
        let chosen: [NodeID] = selectedOptions(of: id)
        guard let first: NodeID = options(of: id).first, chosen == [first] else { return chosen.isEmpty }
        let isDropDown: Bool = attribute("multiple", of: id) == nil && (HTMLNumber.nonNegativeInteger(attribute("size", of: id)) ?? 1) <= 1
        return isDropDown && parent(of: first) == id && optionValue(of: first).isEmpty
    }
}
