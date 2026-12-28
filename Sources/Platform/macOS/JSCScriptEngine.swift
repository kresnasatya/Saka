import Engine
import JavaScriptCore

// MARK: - JSCScriptEngine

final class JSCScriptEngine: ScriptEngine {
    @MainActor private static let pageGroup: JSContextGroupRef = JSContextGroupCreate()

    private let context: JSGlobalContextRef
    private let family: JSCEngineFamily

    private init(in group: JSContextGroupRef, family: JSCEngineFamily, watching watch: GlobalWatch?) {
        self.context = JSCGlobalWatcher.makeContext(in: group, watching: watch)
        self.family = family
    }

    convenience init(watching watch: GlobalWatch?) {
        let group: JSContextGroupRef = JSContextGroupCreate()
        self.init(in: group, family: JSCEngineFamily(), watching: watch)
        JSContextGroupRelease(group)
    }

    @MainActor
    convenience init(pageWatching watch: GlobalWatch?) {
        self.init(in: Self.pageGroup, family: JSCEngineFamily(), watching: watch)
    }

    func makeRelated(watching watch: GlobalWatch?) -> any ScriptEngine {
        return JSCScriptEngine(in: JSContextGetGroup(context), family: family, watching: watch)
    }

    func global(readableBy reader: JSCEngineFamily) -> JSObjectRef? {
        return family === reader ? JSContextGetGlobalObject(context) : nil
    }

    deinit {
        JSGlobalContextRelease(context)
    }

    func evaluate(_ code: String, as type: ScriptValueType, source: String?) throws -> ScriptValue {
        let values: JSCValueConverter = JSCValueConverter(context: context, family: family)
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
        setGlobalProperty(name, JSCValueConverter(context: context, family: family).make(value))
    }

    func setFunction(_ name: String, parameters: [ScriptValueType], _ body: @escaping ([ScriptValue]) -> ScriptValue) {
        let function: JSCHostFunction = JSCHostFunction(parameters: parameters, family: family, body: body)
        setGlobalProperty(name, function.makeObject(in: context))
    }

    private func setGlobalProperty(_ name: String, _ value: JSValueRef) {
        JSCValueConverter.withJSString(name, {
            JSObjectSetProperty(context, JSContextGetGlobalObject(context), $0, value, JSPropertyAttributes(kJSPropertyAttributeNone), nil)
        })
    }
}
