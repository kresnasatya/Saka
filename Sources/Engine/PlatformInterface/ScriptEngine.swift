// MARK: - ScriptEngine

package protocol ScriptEngine: ScriptFunctions {
    func evaluate(_ code: String, as type: ScriptValueType, source: String?) throws -> ScriptValue
    func setGlobal(_ name: String, _ value: ScriptValue)

    func openScope(_ scope: ScriptScope) throws
    func call(_ name: String, _ arguments: [ScriptValue], as type: ScriptValueType) throws -> ScriptValue

    func makeRelated(watching: GlobalWatch?) -> any ScriptEngine
}

extension ScriptEngine {
    func makeRelated() -> any ScriptEngine {
        return makeRelated(watching: nil)
    }

    func run(_ code: String, source: String? = nil) throws {
        _ = try evaluate(code, as: .nothing, source: source)
    }

    func evaluate<T: ScriptArgument>(_ code: String) throws -> T {
        return T(scriptValue: try evaluate(code, as: T.scriptType, source: nil))
    }

    func call(_ name: String, _ arguments: [ScriptValue] = []) throws {
        _ = try call(name, arguments, as: .nothing)
    }

    func call<T: ScriptArgument>(_ name: String, _ arguments: [ScriptValue] = []) throws -> T {
        return T(scriptValue: try call(name, arguments, as: T.scriptType))
    }
}
