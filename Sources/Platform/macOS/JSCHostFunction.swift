import Engine
import JavaScriptCore

// MARK: - JSCHostFunction

final class JSCHostFunction {
    private let parameters: [ScriptValueType]
    private let family: JSCEngineFamily
    private let body: ([ScriptValue]) -> ScriptValue

    init(parameters: [ScriptValueType], family: JSCEngineFamily, body: @escaping ([ScriptValue]) -> ScriptValue) {
        self.parameters = parameters
        self.family = family
        self.body = body
    }

    func makeObject(in context: JSContextRef) -> JSObjectRef {
        return JSObjectMake(context, Self.scriptClass, Unmanaged.passRetained(self).toOpaque())
    }

    private func call(_ arguments: UnsafeBufferPointer<JSValueRef?>, _ values: JSCValueConverter, exception: UnsafeMutablePointer<JSValueRef?>?) -> JSValueRef? {
        var converted: [ScriptValue] = []
        converted.reserveCapacity(parameters.count)
        for (index, type) in parameters.enumerated() {
            let argument: JSValueRef? = index < arguments.count ? arguments[index] : JSValueMakeUndefined(values.context)
            guard let argument: JSValueRef,
                let value: ScriptValue = values.read(argument, as: type, exception: exception)
            else { return JSValueMakeUndefined(values.context) }
            converted.append(value)
        }
        return values.make(body(converted))
    }

    nonisolated(unsafe) private static let scriptClass: JSClassRef = {
        var definition: JSClassDefinition = kJSClassDefinitionEmpty
        definition.callAsFunction = { context, object, _, count, arguments, exception in
            guard let context: JSContextRef, let pointer: UnsafeMutableRawPointer = JSObjectGetPrivate(object) else { return nil }
            let function: JSCHostFunction = Unmanaged<JSCHostFunction>.fromOpaque(pointer).takeUnretainedValue()
            return function.call(
                UnsafeBufferPointer(start: arguments, count: count),
                JSCValueConverter(context: context, family: function.family),
                exception: exception
            )
        }
        definition.finalize = { object in
            guard let pointer: UnsafeMutableRawPointer = JSObjectGetPrivate(object) else { return }
            Unmanaged<JSCHostFunction>.fromOpaque(pointer).release()
        }
        return JSClassCreate(&definition)
    }()
}
