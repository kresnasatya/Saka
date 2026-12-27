// MARK: - FormEntries

struct FormEntries {
    private let entries: [(name: String, value: String?)]

    init() {
        self.entries = []
    }

    // HTML §4.10.22.4 "Constructing the entry list"
    @MainActor
    init(form: ElementRef, submitter: NodeID?) {
        self.entries = treeToList(form.ref).compactMap({ $0.element }).compactMap({ (field: ElementRef) -> (name: String, value: String?)? in
            guard let name: String = field.attributes["name"], !name.isEmpty, !field.ref.dom.isDisabledField(field.id) else { return nil }
            if field.tag == "input", field.attributes["type"]?.lowercased() == "file" { return (name: name, value: nil) }
            return Self.value(of: field, isSubmitter: field.id == submitter).map({ (name: name, value: $0) })
        })
    }

    @MainActor
    private static func value(of field: ElementRef, isSubmitter: Bool) -> String? {
        switch field.tag {
        case "input":
            switch field.attributes["type"]?.lowercased() {
            case "checkbox", "radio": return field.isChecked ? field.attributes["value"] ?? "on" : nil
            case "submit", "button", "reset", "image": return isSubmitter ? field.attributes["value"] ?? "" : nil
            default: return field.attributes["value"] ?? ""
            }
        case "button": return isSubmitter ? field.attributes["value"] ?? "" : nil
        case "textarea": return text(of: field)
        case "select":
            let options: [ElementRef] = treeToList(field.ref).compactMap({ $0.element }).filter({ $0.tag == "option" })
            let chosen: ElementRef? = options.last(where: { $0.attributes["selected"] != nil }) ?? options.first
            return chosen.map({ $0.attributes["value"] ?? text(of: $0) })
        default: return nil
        }
    }

    @MainActor
    private static func text(of element: ElementRef) -> String {
        return treeToList(element.ref).compactMap({ $0.text?.text }).joined()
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
