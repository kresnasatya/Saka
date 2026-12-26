// MARK: - AttributeList

// DOM §4.9 "attribute list": the attributes of an element, in the order they were added.
struct AttributeList {
    private(set) var values: [String: String] = [:]
    private(set) var names: [String] = []

    init() {}

    init(_ values: [String: String]) {
        self.values = values
        self.names = values.keys.sorted()
    }

    mutating func set(_ name: String, _ value: String) {
        if values.updateValue(value, forKey: name) == nil { names.append(name) }
    }

    // HTML §13.2.5.33: of two attributes with the same name in a tag, the first counts.
    mutating func add(_ name: String, _ value: String) {
        if values[name] == nil { set(name, value) }
    }

    mutating func remove(_ name: String) {
        if values.removeValue(forKey: name) != nil { names.removeAll(where: { $0 == name }) }
    }

    mutating func replace(with newValues: [String: String]) {
        names.removeAll(where: { newValues[$0] == nil })
        names += newValues.keys.filter({ values[$0] == nil }).sorted()
        values = newValues
    }
}
