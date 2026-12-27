// MARK: - DocumentBridge

final class DocumentBridge {
    private let frame: @MainActor () -> Frame?
    private let node: @MainActor (Int) -> NodeID?

    init(frame: @escaping @MainActor () -> Frame?, node: @escaping @MainActor (Int) -> NodeID?) {
        self.frame = frame
        self.node = node
    }

    func register(on engine: any ScriptEngine) {
        engine.define("_parseDocument", {
            [self] (markup: String) -> Int in
            make({ (frame: Frame) -> NodeID? in
                guard let document: NodeID = frame.dom.addDocument(parsedFrom: markup) else { return nil }
                frame.skipScripts(in: frame.dom.ref(document))
                return document
            })
        })
        engine.define("_createDoctype", {
            [self] (name: String, publicID: String, systemID: String) -> Int in
            make({ $0.dom.createDoctype(DOMDoctypeData(name: name, publicID: publicID, systemID: systemID)) })
        })
        engine.define("_pageDoctype", { [self] () -> Int in make({ $0.dom.links.documents.pageDoctype }) })
        engine.define("_doctype", {
            [self] (handle: Int) -> [String: String] in
            MainActor.assumeIsolated({
                guard let data: DOMDoctypeData = node(handle).flatMap({ frame()?.dom.doctype($0) }) else { return [:] }
                return ["name": data.name, "publicId": data.publicID, "systemId": data.systemID]
            })
        })
        registerOwners(on: engine)
        registerTitles(on: engine)
    }

    private func registerOwners(on engine: any ScriptEngine) {
        engine.define("_ownerDocument", {
            [self] (handle: Int) -> Int in
            make({ (frame: Frame) -> NodeID? in node(handle).flatMap({ frame.dom.ownerDocument(of: $0) }) })
        })
        engine.define("_setOwnerDocument", {
            [self] (handle: Int, document: Int) -> Void in
            MainActor.assumeIsolated({
                guard let id: NodeID = node(handle) else { return }
                frame()?.dom.links.documents.setOwner(node(document), of: id)
            })
        })
    }

    private func registerTitles(on engine: any ScriptEngine) {
        engine.define("_titleIn", {
            [self] (handle: Int) -> String in
            MainActor.assumeIsolated({ node(handle).flatMap({ frame()?.title(in: $0) }) ?? "" })
        })
        engine.define("_setTitleIn", {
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
