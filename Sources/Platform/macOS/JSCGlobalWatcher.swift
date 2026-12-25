import Engine
import JavaScriptCore

// MARK: - JSCGlobalWatcher

final class JSCGlobalWatcher {
    private let watch: GlobalWatch
    private var isLooking: Bool = false

    private init(_ watch: GlobalWatch) {
        self.watch = watch
    }

    static func makeContext(in group: JSContextGroupRef, watching watch: GlobalWatch?) -> JSGlobalContextRef {
        guard let watch: GlobalWatch else { return JSGlobalContextCreateInGroup(group, nil) }
        let context: JSGlobalContextRef = JSGlobalContextCreateInGroup(group, globalClass)
        JSObjectSetPrivate(JSContextGetGlobalObject(context), Unmanaged.passRetained(JSCGlobalWatcher(watch)).toOpaque())
        return context
    }

    private func look(for name: JSStringRef, on global: JSObjectRef, in context: JSContextRef) {
        guard !isLooking else { return }
        let text: String = JSStringCopyCFString(nil, name) as String
        guard watch.names.contains(text) else { return }
        isLooking = true
        let isFound: Bool = JSObjectHasProperty(context, global, name)
        isLooking = false
        if !isFound { watch.report(text) }
    }

    nonisolated(unsafe) private static let globalClass: JSClassRef = "Object".withCString({ (name: UnsafePointer<CChar>) -> JSClassRef in
        var definition: JSClassDefinition = kJSClassDefinitionEmpty
        definition.className = name
        definition.hasProperty = { context, object, name in
            guard let context: JSContextRef, let object: JSObjectRef, let name: JSStringRef,
                let pointer: UnsafeMutableRawPointer = JSObjectGetPrivate(object)
            else { return false }
            Unmanaged<JSCGlobalWatcher>.fromOpaque(pointer).takeUnretainedValue().look(for: name, on: object, in: context)
            return false
        }
        definition.finalize = { object in
            guard let pointer: UnsafeMutableRawPointer = JSObjectGetPrivate(object) else { return }
            Unmanaged<JSCGlobalWatcher>.fromOpaque(pointer).release()
        }
        return JSClassCreate(&definition)
    })
}
