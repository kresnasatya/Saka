// MARK: - HTTPHeaders

/// RFC 9110 §5.1: field names are case-insensitive.
package struct HTTPHeaders: Sendable {
    private struct Field: Sendable {
        let name: String
        let value: String
    }

    private var fields: [String: Field] = [:]

    package init(_ values: [String: String] = [:]) {
        for (name, value) in values {
            self[name] = value
        }
    }

    package subscript(name: String) -> String? {
        get { fields[name.lowercased()]?.value }
        set { fields[name.lowercased()] = newValue.map({ (value: String) -> Field in Field(name: name, value: value) }) }
    }

    package var values: [String: String] {
        var values: [String: String] = [:]
        for field: Field in fields.values {
            values[field.name] = field.value
        }
        return values
    }

    var lowercased: [String: String] {
        fields.mapValues(\.value)
    }
}
