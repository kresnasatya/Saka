import Engine
import Foundation
import JavaScriptCore

// MARK: - JSCScopeSources

final class JSCScopeSources: @unchecked Sendable {
    static let shared: JSCScopeSources = JSCScopeSources()

    private let lock: NSLock = NSLock()
    private var scripts: [String: (source: String, script: JSStringRef)] = [:]

    func withScript<T>(of scope: ScriptScope, _ body: (JSStringRef) -> T) -> T {
        let script: JSStringRef = lock.withLock({ JSStringRetain(findOrMake(scope)) })
        defer { JSStringRelease(script) }
        return body(script)
    }

    private func findOrMake(_ scope: ScriptScope) -> JSStringRef {
        let names: String = scope.functions.map(\.name).joined(separator: ",")
        if let known: (source: String, script: JSStringRef) = scripts[names] {
            if known.source == scope.source { return known.script }
            JSStringRelease(known.script)
        }
        let script: JSStringRef = JSStringCreateWithUTF8CString("(function (\(names)) {\(scope.source)\n})")
        scripts[names] = (scope.source, script)
        return script
    }
}
