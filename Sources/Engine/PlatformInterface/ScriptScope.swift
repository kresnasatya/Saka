// MARK: - ScriptScope

package final class ScriptScope: ScriptFunctions {
    package let source: String
    package private(set) var functions: [ScriptFunction] = []

    package init(source: String) {
        self.source = source
    }

    package func setFunction(_ name: String, parameters: [ScriptValueType], _ body: @escaping ([ScriptValue]) -> ScriptValue) {
        functions.append(ScriptFunction(name: name, parameters: parameters, body: body))
    }
}

// MARK: - ScriptFunction

package struct ScriptFunction {
    package let name: String
    package let parameters: [ScriptValueType]
    package let body: ([ScriptValue]) -> ScriptValue

    package init(name: String, parameters: [ScriptValueType], body: @escaping ([ScriptValue]) -> ScriptValue) {
        self.name = name
        self.parameters = parameters
        self.body = body
    }
}
