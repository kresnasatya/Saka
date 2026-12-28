// MARK: - ScriptFunctions

package protocol ScriptFunctions: AnyObject {
    func setFunction(_ name: String, parameters: [ScriptValueType], _ body: @escaping ([ScriptValue]) -> ScriptValue)
}

extension ScriptFunctions {
    func define<each A: ScriptArgument, R: ScriptResult>(_ name: String, _ body: @escaping (repeat each A) -> R) {
        setFunction(name, parameters: Self.types(of: repeat (each A).self), { (values: [ScriptValue]) -> ScriptValue in
            var arguments: ScriptArgumentReader = ScriptArgumentReader(values: values)
            return body(repeat arguments.next((each A).self)).scriptValue
        })
    }

    func define<each A: ScriptArgument>(_ name: String, _ body: @escaping (repeat each A) -> Void) {
        setFunction(name, parameters: Self.types(of: repeat (each A).self), { (values: [ScriptValue]) -> ScriptValue in
            var arguments: ScriptArgumentReader = ScriptArgumentReader(values: values)
            body(repeat arguments.next((each A).self))
            return .undefined
        })
    }

    private static func types<each A: ScriptArgument>(of _: repeat (each A).Type) -> [ScriptValueType] {
        var types: [ScriptValueType] = []
        repeat types.append((each A).scriptType)
        return types
    }
}

// MARK: - ScriptArgumentReader

private struct ScriptArgumentReader {
    let values: [ScriptValue]
    var index: Int = 0

    mutating func next<T: ScriptArgument>(_: T.Type) -> T {
        defer { index += 1 }
        return T(scriptValue: values[index])
    }
}
