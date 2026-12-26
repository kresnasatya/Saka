import Foundation

// MARK: - ScriptArgument

protocol ScriptArgument {
    static var scriptType: ScriptValueType { get }

    init(scriptValue: ScriptValue)
}

extension Bool: ScriptArgument {
    static var scriptType: ScriptValueType { .bool }

    init(scriptValue: ScriptValue) {
        guard case .bool(let value) = scriptValue else {
            self = false
            return
        }
        self = value
    }
}

extension String: ScriptArgument {
    static var scriptType: ScriptValueType { .string }

    init(scriptValue: ScriptValue) {
        guard case .string(let value) = scriptValue else {
            self = ""
            return
        }
        self = value
    }
}

extension Optional: ScriptArgument where Wrapped == String {
    static var scriptType: ScriptValueType { .optionalString }

    init(scriptValue: ScriptValue) {
        guard case .string(let value) = scriptValue else {
            self = nil
            return
        }
        self = value
    }
}

extension Array: ScriptArgument where Element: ScriptNumber {
    static var scriptType: ScriptValueType { .numbers }

    init(scriptValue: ScriptValue) {
        guard case .numbers(let values) = scriptValue else {
            self = []
            return
        }
        self = values.map({ Element(scriptNumber: $0) })
    }
}

// MARK: - ScriptNumber

protocol ScriptNumber: ScriptArgument {
    init(scriptNumber: Double)
    var scriptDouble: Double { get }
}

extension ScriptNumber {
    static var scriptType: ScriptValueType { .number }

    init(scriptValue: ScriptValue) {
        guard case .number(let value) = scriptValue else {
            self.init(scriptNumber: 0)
            return
        }
        self.init(scriptNumber: value)
    }
}

extension Double: ScriptNumber {
    var scriptDouble: Double { self }

    init(scriptNumber: Double) {
        self = scriptNumber
    }
}

extension Int: ScriptNumber {
    var scriptDouble: Double { Double(self) }

    init(scriptNumber: Double) {
        if let exact: Int = Int(exactly: scriptNumber.rounded(.towardZero)) {
            self = exact
        } else if scriptNumber.isNaN {
            self = 0
        } else {
            self = scriptNumber < 0 ? .min : .max
        }
    }
}
