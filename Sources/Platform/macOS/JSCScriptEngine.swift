import Engine
import JavaScriptCore

// MARK: - JSCScriptEngine

final class JSCScriptEngine: ScriptEngine {
    private let context: JSGlobalContextRef

    init(watching watch: GlobalWatch?) {
        let group: JSContextGroupRef = JSContextGroupCreate()
        self.context = JSCGlobalWatcher.makeContext(in: group, watching: watch)
        JSContextGroupRelease(group)
    }

    private init(relatedTo other: JSCScriptEngine, watching watch: GlobalWatch?) {
        self.context = JSCGlobalWatcher.makeContext(in: JSContextGetGroup(other.context), watching: watch)
    }

    func makeRelated(watching watch: GlobalWatch?) -> any ScriptEngine {
        return JSCScriptEngine(relatedTo: self, watching: watch)
    }

    func global(readableFrom reader: JSContextRef) -> JSObjectRef? {
        return JSContextGetGroup(context) == JSContextGetGroup(reader) ? JSContextGetGlobalObject(context) : nil
    }

    deinit {
        JSGlobalContextRelease(context)
    }

    func evaluate(_ code: String, as type: ScriptValueType, source: String?) throws -> ScriptValue {
        let values: JSCValueConverter = JSCValueConverter(context: context)
        var exception: JSValueRef? = nil
        let result: JSValueRef? = JSCValueConverter.withJSString(code, { (script: JSStringRef) -> JSValueRef? in
            guard let source: String else { return JSEvaluateScript(context, script, nil, nil, 1, &exception) }
            return JSCValueConverter.withJSString(source, { JSEvaluateScript(context, script, nil, $0, 1, &exception) })
        })
        if exception == nil, let result: JSValueRef,
            let value: ScriptValue = values.read(result, as: type, exception: &exception)
        {
            return value
        }
        throw exception.map({ values.error($0) }) ?? ScriptError(message: "unknown error", stack: nil)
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
