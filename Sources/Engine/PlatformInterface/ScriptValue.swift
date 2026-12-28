// MARK: - ScriptValue

package enum ScriptValue {
    case undefined
    case bool(Bool)
    case number(Double)
    case string(String)
    case numbers([Double])
    case object([String: ScriptValue])
    case scope(of: any ScriptEngine)
}

// MARK: - ScriptValueType

package enum ScriptValueType {
    case nothing
    case bool
    case number
    case string
    case optionalString
    case numbers
}

// MARK: - ScriptError

package struct ScriptError: Error, Equatable {
    package let message: String
    package let stack: String?

    package init(message: String, stack: String?) {
        self.message = message
        self.stack = stack
    }
}
