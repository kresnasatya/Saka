import Engine
import JavaScriptCore

// MARK: - JSCScriptEngine

final class JSCScriptEngine: ScriptEngine {
    @MainActor private static let pageGroup: JSContextGroupRef = JSContextGroupCreate()

    private let context: JSGlobalContextRef
    private let family: JSCEngineFamily
    private var scope: JSObjectRef?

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

    func scope(readableBy reader: JSCEngineFamily) -> JSObjectRef? {
        return family === reader ? scope : nil
    }

    deinit {
        if let scope: JSObjectRef { JSValueUnprotect(context, scope) }
        JSGlobalContextRelease(context)
    }

    private var values: JSCValueConverter { JSCValueConverter(context: context, family: family) }

    func evaluate(_ code: String, as type: ScriptValueType, source: String?) throws -> ScriptValue {
        return try read(as: type, { (exception: inout JSValueRef?) -> JSValueRef? in
            JSCValueConverter.withJSString(code, { (script: JSStringRef) -> JSValueRef? in
                guard let source: String else { return JSEvaluateScript(context, script, nil, nil, 1, &exception) }
                return JSCValueConverter.withJSString(source, { JSEvaluateScript(context, script, nil, $0, 1, &exception) })
            })
        })
    }

    private func read(as type: ScriptValueType, _ run: (inout JSValueRef?) -> JSValueRef?) throws -> ScriptValue {
        var exception: JSValueRef? = nil
        let result: JSValueRef? = run(&exception)
        if exception == nil, let result: JSValueRef,
            let value: ScriptValue = values.read(result, as: type, exception: &exception)
        {
            return value
        }
        throw exception.map({ values.error($0) }) ?? ScriptError(message: "unknown error", stack: nil)
    }

    // MARK: - Globals

    func setGlobal(_ name: String, _ value: ScriptValue) {
        setGlobalProperty(name, values.make(value))
    }

    func setFunction(_ name: String, parameters: [ScriptValueType], _ body: @escaping ([ScriptValue]) -> ScriptValue) {
        setGlobalProperty(name, makeFunction(ScriptFunction(name: name, parameters: parameters, body: body)))
    }

    private func makeFunction(_ function: ScriptFunction) -> JSObjectRef {
        return JSCHostFunction(parameters: function.parameters, family: family, body: function.body).makeObject(in: context)
    }

    private func setGlobalProperty(_ name: String, _ value: JSValueRef) {
        JSCValueConverter.withJSString(name, {
            JSObjectSetProperty(context, JSContextGetGlobalObject(context), $0, value, JSPropertyAttributes(kJSPropertyAttributeNone), nil)
        })
    }

    // MARK: - Private scope

    func openScope(_ scope: ScriptScope) throws {
        precondition(self.scope == nil, "an engine has one scope")
        _ = try read(as: .nothing, { (exception: inout JSValueRef?) -> JSValueRef? in
            let maker: JSValueRef? = JSCScopeSources.shared.withScript(of: scope, {
                (script: JSStringRef) -> JSValueRef? in
                JSCValueConverter.withJSString("[native code]", { JSEvaluateScript(context, script, nil, $0, 1, &exception) })
            })
            guard let maker: JSObjectRef else { return nil }
            let made: JSValueRef? = withProtected(scope.functions, makeFunction, {
                JSObjectCallAsFunction(context, maker, nil, $0.count, $0, &exception)
            })
            guard let made: JSValueRef, JSValueIsObject(context, made) else { return nil }
            JSValueProtect(context, made)
            self.scope = made
            return made
        })
    }

    func call(_ name: String, _ arguments: [ScriptValue], as type: ScriptValueType) throws -> ScriptValue {
        return try read(as: type, { (exception: inout JSValueRef?) -> JSValueRef? in
            guard let scope: JSObjectRef,
                let function: JSValueRef = JSCValueConverter.withJSString(name, { JSObjectGetProperty(context, scope, $0, &exception) }),
                JSValueIsObject(context, function), JSObjectIsFunction(context, function)
            else { return nil }
            return withProtected(arguments, values.make, {
                JSObjectCallAsFunction(context, function, scope, $0.count, $0, &exception)
            })
        })
    }

    private func withProtected<Item, Result>(_ items: [Item], _ make: (Item) -> JSValueRef, _ body: ([JSValueRef?]) -> Result) -> Result {
        let made: [JSValueRef] = items.map({ (item: Item) -> JSValueRef in
            let value: JSValueRef = make(item)
            JSValueProtect(context, value)
            return value
        })
        defer { for value: JSValueRef in made { JSValueUnprotect(context, value) } }
        return body(made)
    }
}
