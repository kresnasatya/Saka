import Engine
import JavaScriptCore

// MARK: - JSCValueConverter

struct JSCValueConverter {
    let context: JSContextRef
    let family: JSCEngineFamily

    // MARK: - From JavaScript

    func read(_ value: JSValueRef, as type: ScriptValueType, exception: UnsafeMutablePointer<JSValueRef?>?) -> ScriptValue? {
        switch type {
        case .nothing:
            return .undefined
        case .bool:
            return .bool(JSValueToBoolean(context, value))
        case .number:
            return number(value, exception: exception).map({ ScriptValue.number($0) })
        case .string:
            return string(value, exception: exception).map({ ScriptValue.string($0) })
        case .optionalString:
            if isMissing(value) { return .undefined }
            return string(value, exception: exception).map({ ScriptValue.string($0) })
        case .numbers:
            return numbers(value, exception: exception).map({ ScriptValue.numbers($0) })
        }
    }

    func error(_ exception: JSValueRef) -> ScriptError {
        return ScriptError(message: string(exception, exception: nil) ?? "unknown error", stack: stack(of: exception))
    }

    private func stack(of exception: JSValueRef) -> String? {
        guard JSValueIsObject(context, exception), let object: JSObjectRef = JSValueToObject(context, exception, nil) else { return nil }
        if let stack: String = text("stack", of: object) { return stack }
        guard let source: String = text("sourceURL", of: object),
            let line: JSValueRef = property("line", of: object), JSValueIsNumber(context, line)
        else { return nil }
        return string(line, exception: nil).map({ "\(source):\($0)" })
    }

    private func text(_ name: String, of object: JSObjectRef) -> String? {
        guard let value: JSValueRef = property(name, of: object), JSValueIsString(context, value) else { return nil }
        return string(value, exception: nil)
    }

    private func property(_ name: String, of object: JSObjectRef) -> JSValueRef? {
        var thrown: JSValueRef? = nil
        let value: JSValueRef? = Self.withJSString(name, { JSObjectGetProperty(context, object, $0, &thrown) })
        return thrown == nil ? value : nil
    }

    private func isMissing(_ value: JSValueRef) -> Bool {
        return JSValueIsUndefined(context, value) || JSValueIsNull(context, value)
    }

    private func number(_ value: JSValueRef, exception: UnsafeMutablePointer<JSValueRef?>?) -> Double? {
        var thrown: JSValueRef? = nil
        let number: Double = JSValueToNumber(context, value, &thrown)
        guard thrown == nil else {
            exception?.pointee = thrown
            return nil
        }
        return number
    }

    private func string(_ value: JSValueRef, exception: UnsafeMutablePointer<JSValueRef?>?) -> String? {
        guard let copy: JSStringRef = JSValueToStringCopy(context, value, exception) else { return nil }
        defer { JSStringRelease(copy) }
        let units: UnsafeBufferPointer<JSChar> = UnsafeBufferPointer(
            start: JSStringGetCharactersPtr(copy), count: JSStringGetLength(copy)
        )
        return String(decoding: units, as: UTF16.self)
    }

    private func numbers(_ value: JSValueRef, exception: UnsafeMutablePointer<JSValueRef?>?) -> [Double]? {
        if isMissing(value) { return [] }
        var thrown: JSValueRef? = nil
        guard let list: JSObjectRef = JSValueToObject(context, value, &thrown),
            let lengthValue: JSValueRef = Self.withJSString("length", { JSObjectGetProperty(context, list, $0, &thrown) }),
            thrown == nil,
            let length: Double = number(lengthValue, exception: &thrown)
        else {
            exception?.pointee = thrown
            return nil
        }
        var result: [Double] = []
        for index in 0..<UInt32(max(0, min(length, Double(UInt32.max)))) {
            guard let item: JSValueRef = JSObjectGetPropertyAtIndex(context, list, index, &thrown), thrown == nil,
                let converted: Double = number(item, exception: &thrown)
            else {
                exception?.pointee = thrown
                return nil
            }
            result.append(converted)
        }
        return result
    }

    // MARK: - To JavaScript

    func make(_ value: ScriptValue) -> JSValueRef {
        switch value {
        case .undefined:
            return JSValueMakeUndefined(context)
        case .bool(let bool):
            return JSValueMakeBoolean(context, bool)
        case .number(let number):
            return JSValueMakeNumber(context, number)
        case .string(let string):
            return Self.withJSString(string, { JSValueMakeString(context, $0) })
        case .numbers(let numbers):
            let items: [JSValueRef?] = numbers.map({ JSValueMakeNumber(context, $0) })
            return JSObjectMakeArray(context, items.count, items, nil)
        case .object(let properties):
            let object: JSObjectRef = JSObjectMake(context, nil, nil)
            for (name, property) in properties {
                Self.withJSString(name, {
                    JSObjectSetProperty(context, object, $0, make(property), JSPropertyAttributes(kJSPropertyAttributeNone), nil)
                })
            }
            return object
        case .global(let engine):
            return (engine as? JSCScriptEngine)?.global(readableBy: family) ?? JSValueMakeUndefined(context)
        }
    }

    static func withJSString<T>(_ string: String, _ body: (JSStringRef) -> T) -> T {
        let units: [UInt16] = Array(string.utf16)
        let copy: JSStringRef = JSStringCreateWithCharacters(units, units.count)
        defer { JSStringRelease(copy) }
        return body(copy)
    }
}
