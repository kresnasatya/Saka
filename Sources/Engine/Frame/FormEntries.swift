// MARK: - FormEntries

struct FormEntries {
    private let entries: [(name: String, value: String?)]

    init() {
        self.entries = []
    }

    // HTML §4.10.22.4 "Constructing the entry list"
    @MainActor
    init(form: ElementRef, submitter: NodeID?) {
        self.entries = form.ref.dom.fields(of: form.id).compactMap({ form.ref.dom.ref($0).element }).flatMap({ (field: ElementRef) -> [(name: String, value: String?)] in
            guard let name: String = field.attributes["name"], !name.isEmpty, !field.ref.dom.isDisabledField(field.id) else { return [] }
            if field.tag == "input", field.attributes["type"]?.lowercased() == "file" { return [(name: name, value: nil)] }
            let values: [String] = Self.values(of: field, isSubmitter: field.id == submitter)
            return values.map({ (name: name, value: $0) }) + (values.isEmpty ? [] : Self.direction(of: field))
        })
    }

    // HTML §4.10.19.2
    @MainActor
    private static func direction(of field: ElementRef) -> [(name: String, value: String?)] {
        guard let name: String = field.attributes["dirname"], !name.isEmpty, field.ref.dom.directionIsOfValue(field.id) else { return [] }
        return [(name: name, value: field.ref.dom.direction(of: field.id).rawValue)]
    }

    @MainActor
    private static func values(of field: ElementRef, isSubmitter: Bool) -> [String] {
        switch field.tag {
        case "input":
            switch field.attributes["type"]?.lowercased() {
            case "checkbox", "radio": return field.isChecked ? [field.attributes["value"] ?? "on"] : []
            case "submit", "button", "reset", "image": return isSubmitter ? [field.attributes["value"] ?? ""] : []
            default: return [field.attributes["value"] ?? ""]
            }
        case "button": return isSubmitter ? [field.attributes["value"] ?? ""] : []
        case "textarea": return [field.ref.dom.textAreaValue(of: field.id)]
        case "select":
            let dom: DOMTree = field.ref.dom
            return dom.selectedOptions(of: field.id).filter({ !dom.isDisabledOption($0) }).map({ dom.optionValue(of: $0) })
        default: return []
        }
    }
}

// MARK: - ScriptResult

extension FormEntries: ScriptResult {
    var scriptValue: ScriptValue {
        var values: [String: ScriptValue] = ["count": .number(Double(entries.count))]
        for (index, entry) in entries.enumerated() {
            values[String(index)] = .object(["name": .string(entry.name), "value": .string(entry.value ?? ""), "isFile": .bool(entry.value == nil)])
        }
        return .object(values)
    }
}
