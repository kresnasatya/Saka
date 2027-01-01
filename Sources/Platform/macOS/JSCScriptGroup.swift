import Engine
import JavaScriptCore

// MARK: - JSCScriptGroup

final class JSCScriptGroup: ScriptGroup, @unchecked Sendable {
    let reference: JSContextGroupRef

    init() {
        self.reference = JSContextGroupCreate()
    }

    deinit {
        JSContextGroupRelease(reference)
    }
}
