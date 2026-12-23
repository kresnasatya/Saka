import Engine
import JavaScriptCore

// MARK: - JSCScriptEngine

final class JSCScriptEngine: ScriptEngine {
    private let context: JSGlobalContextRef

    init() {
        let group: JSContextGroupRef = JSContextGroupCreate()
        self.context = JSGlobalContextCreateInGroup(group, nil)
        JSContextGroupRelease(group)
    }

    deinit {
        JSGlobalContextRelease(context)
    }

    func evaluate(_ code: String, as type: ScriptValueType) throws -> ScriptValue {
        let values: JSCValueConverter = JSCValueConverter(context: context)
        var exception: JSValueRef? = nil
        let result: JSValueRef? = JSCValueConverter.withJSString(code, { JSEvaluateScript(context, $0, nil, nil, 1, &exception) })
        if exception == nil, let result: JSValueRef,
            let value: ScriptValue = values.read(result, as: type, exception: &exception)
        {
            return value
        }
        throw ScriptError(message: exception.map({ values.describe($0) }) ?? "unknown error")
    }

    func setGlobal(_ name: String, _ value: ScriptValue) {
        setGlobalProperty(name, JSCValueConverter(context: context).make(value))
    }

    func setFunction(_ name: String, parameters: [ScriptValueType], _ body: @escaping ([ScriptValue]) -> ScriptValue) {
        let function: JSCHostFunction = JSCHostFunction(parameters: parameters, body: body)
        setGlobalProperty(name, function.makeObject(in: context))
    }

    private func setGlobalProperty(_ name: String, _ value: JSValueRef) {
        JSCValueConverter.withJSString(name, {
            JSObjectSetProperty(context, JSContextGetGlobalObject(context), $0, value, JSPropertyAttributes(kJSPropertyAttributeNone), nil)
        })
    }
}
