// MARK: - ScriptValue

enum ScriptValue {
    case undefined
    case bool(Bool)
    case number(Double)
    case string(String)
    case numbers([Double])
    case object([String: ScriptValue])
}

// MARK: - ScriptValueType

enum ScriptValueType {
    case nothing
    case bool
    case number
    case string
    case optionalString
    case numbers
}

// MARK: - ScriptError

struct ScriptError: Error, Equatable {
    let message: String
}
