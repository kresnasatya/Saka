// MARK: - DocumentBridge

final class DocumentBridge {
    private let frame: @MainActor () -> Frame?
    private let node: @MainActor (Int) -> NodeID?

    init(frame: @escaping @MainActor () -> Frame?, node: @escaping @MainActor (Int) -> NodeID?) {
        self.frame = frame
        self.node = node
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("_parseDocument", {
            [self] (markup: String) -> Int in
            make({ (frame: Frame) -> NodeID? in
                guard let document: NodeID = frame.dom.addDocument(parsedFrom: markup) else { return nil }
                frame.skipScripts(in: frame.dom.ref(document))
                frame.noteIdleScripts(frame.dom.scripts(in: document))
                return document
            })
        })
        functions.define("_createDoctype", {
            [self] (name: String, publicID: String, systemID: String) -> Int in
            make({ $0.dom.createDoctype(DOMDoctypeData(name: name, publicID: publicID, systemID: systemID)) })
        })
        functions.define("_pageDoctype", { [self] () -> Int in make({ $0.dom.links.documents.pageDoctype }) })
        functions.define("_doctype", {
            [self] (handle: Int) -> [String: String] in
            MainActor.assumeIsolated({
                guard let data: DOMDoctypeData = node(handle).flatMap({ frame()?.dom.doctype($0) }) else { return [:] }
                return ["name": data.name, "publicId": data.publicID, "systemId": data.systemID, "mode": data.mode.rawValue]
            })
        })
        registerOwners(on: functions)
        registerTitles(on: functions)
        registerWriting(on: functions)
        registerTextAreas(on: functions)
        registerScripts(on: functions)
    }

    private func registerScripts(on functions: any ScriptFunctions) {
        functions.define("_isForcedAsync", {
            [self] (handle: Int) -> Bool in
            MainActor.assumeIsolated({ node(handle).flatMap({ frame()?.isForcedAsync($0) }) ?? false })
        })
        functions.define("_stopForcingAsync", {
            [self] (handle: Int) -> Void in
            MainActor.assumeIsolated({
                guard let id: NodeID = node(handle) else { return }
                frame()?.setForcedAsync(false, of: id)
            })
        })
    }

    private func registerTextAreas(on functions: any ScriptFunctions) {
        functions.define("_textAreaValue", {
            [self] (handle: Int) -> String in
            MainActor.assumeIsolated({ node(handle).flatMap({ frame()?.dom.textAreaValue(of: $0) }) ?? "" })
        })
        functions.define("_setTextAreaValue", {
            [self] (handle: Int, value: String) -> Void in
            MainActor.assumeIsolated({
                guard let id: NodeID = node(handle) else { return }
                frame()?.setTextAreaValue(value, of: id)
            })
        })
    }

    private func registerWriting(on functions: any ScriptFunctions) {
        functions.define("_writingTarget", {
            [self] () -> String in
            MainActor.assumeIsolated({ (frame()?.writingTarget ?? .ignored).rawValue })
        })
        functions.define("_openDocument", { [self] () -> Void in MainActor.assumeIsolated({ frame()?.openDocument() }) })
        functions.define("_writeToDocument", {
            [self] (text: String) -> Bool in
            MainActor.assumeIsolated({ frame()?.writeToDocument(text) ?? false })
        })
        functions.define("_closeDocument", { [self] () -> Bool in MainActor.assumeIsolated({ frame()?.closeDocument() ?? false }) })
        functions.define("_announceToContainer", { [self] () -> Void in MainActor.assumeIsolated({ frame()?.announceToContainer() }) })
    }

    private func registerOwners(on functions: any ScriptFunctions) {
        functions.define("_ownerDocument", {
            [self] (handle: Int) -> Int in
            make({ (frame: Frame) -> NodeID? in node(handle).flatMap({ frame.dom.ownerDocument(of: $0) }) })
        })
        functions.define("_setOwnerDocument", {
            [self] (handle: Int, document: Int) -> Void in
            MainActor.assumeIsolated({
                guard let id: NodeID = node(handle) else { return }
                frame()?.dom.links.documents.setOwner(node(document), of: id)
            })
        })
    }

    private func registerTitles(on functions: any ScriptFunctions) {
        functions.define("_titleIn", {
            [self] (handle: Int) -> String in
            MainActor.assumeIsolated({ node(handle).flatMap({ frame()?.title(in: $0) }) ?? "" })
        })
        functions.define("_setTitleIn", {
            [self] (handle: Int, title: String) -> Void in
            MainActor.assumeIsolated({
                guard let root: NodeID = node(handle) else { return }
                _ = frame()?.setTitle(title, in: root)
            })
        })
    }

    private func make(_ find: @MainActor (Frame) -> NodeID?) -> Int {
        return MainActor.assumeIsolated({ frame().flatMap({ find($0) }).map({ Int($0.raw) }) ?? -1 })
    }
}
