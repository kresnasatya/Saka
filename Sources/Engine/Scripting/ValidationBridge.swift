// MARK: - ValidationBridge

final class ValidationBridge {
    private let frame: @MainActor () -> Frame?
    private let node: @MainActor (Int) -> NodeID?

    init(frame: @escaping @MainActor () -> Frame?, node: @escaping @MainActor (Int) -> NodeID?) {
        self.frame = frame
        self.node = node
    }

    func register(on functions: any ScriptFunctions, handle: @escaping @MainActor (DOMRef) -> Int) {
        functions.define("_fieldProblems", { [self] (field: Int) -> Int in on(field, { $0.dom.validity(of: $1).rawValue }) ?? 0 })
        functions.define("_isValidated", { [self] (field: Int) -> Bool in on(field, { $0.dom.isValidated($1) }) ?? false })
        functions.define("_validationMessage", { [self] (field: Int) -> String in on(field, { $0.dom.validationMessage(of: $1) }) ?? "" })
        functions.define("_invalidFields", {
            [self] (form: Int) -> [Int] in
            on(form, { (frame: Frame, id: NodeID) -> [Int] in frame.dom.invalidFields(of: id).map({ handle(frame.dom.ref($0)) }) }) ?? []
        })
        functions.define("_setCustomError", {
            [self] (field: Int, message: String) -> Void in
            on(field, { (frame: Frame, id: NodeID) -> Void in
                frame.dom.setCustomError(message, of: id)
                frame.setNeedsStyle(frame.dom.ref(id))
            })
        })
        functions.define("_noteScriptedValue", { [self] (field: Int) -> Void in on(field, { $0.dom.noteValueChange(of: $1, isByUser: false) }) })
        functions.define("_showInvalidField", { [self] (field: Int) -> Void in on(field, { $0.showInvalidField($1) }) })
    }

    @discardableResult
    private func on<Result>(_ handle: Int, _ work: @MainActor (Frame, NodeID) -> Result) -> Result? {
        return MainActor.assumeIsolated({
            guard let frame: Frame = frame(), let id: NodeID = node(handle) else { return nil }
            return work(frame, id)
        })
    }
}
