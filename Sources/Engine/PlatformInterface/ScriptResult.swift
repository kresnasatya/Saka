// MARK: - ScriptResult

protocol ScriptResult {
    var scriptValue: ScriptValue { get }
}

extension Bool: ScriptResult {
    var scriptValue: ScriptValue { .bool(self) }
}

extension Int: ScriptResult {
    var scriptValue: ScriptValue { .number(Double(self)) }
}

extension Double: ScriptResult {
    var scriptValue: ScriptValue { .number(self) }
}

extension String: ScriptResult {
    var scriptValue: ScriptValue { .string(self) }
}

extension Optional: ScriptResult where Wrapped == String {
    var scriptValue: ScriptValue { map({ .string($0) }) ?? .undefined }
}

extension Array: ScriptResult where Element: ScriptNumber {
    var scriptValue: ScriptValue { .numbers(map({ $0.scriptDouble })) }
}

extension Dictionary: ScriptResult where Key == String, Value: ScriptResult {
    var scriptValue: ScriptValue { .object(mapValues({ $0.scriptValue })) }
}

// MARK: - ScriptGlobal

struct ScriptGlobal: ScriptResult {
    let engine: (any ScriptEngine)?

    var scriptValue: ScriptValue { engine.map({ .global($0) }) ?? .undefined }
}
