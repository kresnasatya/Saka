// MARK: - WindowBridge

final class WindowBridge {
    private static let noWindow: Int = -1
    private static let notAnIframe: Int = -2

    private let frame: @MainActor () -> Frame?
    private let element: @MainActor (Int) -> ElementRef?

    init(frame: @escaping @MainActor () -> Frame?, element: @escaping @MainActor (Int) -> ElementRef?) {
        self.frame = frame
        self.element = element
    }

    func register(on functions: any ScriptFunctions) {
        registerRelatives(on: functions)
        registerContents(on: functions)
        registerActions(on: functions)
    }

    // MARK: - Relatives

    // HTML §7.2.2.4: the top window is its own parent.
    private func registerRelatives(on functions: any ScriptFunctions) {
        functions.define("_windowID", {
            [self] () -> Int in
            MainActor.assumeIsolated({ frame()?.windowID ?? Self.noWindow })
        })

        functions.define("_windowExists", {
            [self] (id: Int) -> Bool in
            MainActor.assumeIsolated({ window(id) != nil })
        })

        functions.define("_parentWindow", {
            [self] (id: Int) -> Int in
            MainActor.assumeIsolated({
                guard let window: Frame = window(id) else { return Self.noWindow }
                return window.parentFrame?.windowID ?? window.windowID
            })
        })

        functions.define("_topWindow", {
            [self] () -> Int in
            MainActor.assumeIsolated({ frame()?.tab?.rootFrame.windowID ?? Self.noWindow })
        })

        functions.define("_childWindows", {
            [self] (id: Int) -> [Int] in
            MainActor.assumeIsolated({ window(id)?.childFrames.map(\.windowID) ?? [] })
        })

        functions.define("_windowName", { [self] () -> String in MainActor.assumeIsolated({ frame()?.windowName ?? "" }) })
        functions.define("_setWindowName", { [self] (name: String) -> Void in MainActor.assumeIsolated({ frame()?.setWindowName(name) }) })

        // HTML §7.2.2.3 "document-tree child navigable target name property set": the first frame
        // with a name wins. A frame of another origin does not count, but in Saka it does under the
        // name that the page itself gave to its element.
        functions.define("_childNames", {
            [self] (id: Int) -> [String: Int] in
            MainActor.assumeIsolated({
                guard let window: Frame = window(id) else { return [:] }
                let named: [(String, Frame)] = window.childFrames.filter({ !$0.windowName.isEmpty }).map({ ($0.windowName, $0) })
                return Dictionary(named, uniquingKeysWith: { first, _ in first })
                    .filter({ (name: String, child: Frame) -> Bool in
                        child.origin.isSameOrigin(as: window.origin) || child.links.element.flatMap({ window.dom.attribute("name", of: $0) }) == name
                    })
                    .mapValues(\.windowID)
            })
        })
    }

    // MARK: - Contents

    private func registerContents(on functions: any ScriptFunctions) {
        functions.define("_iframeWindow", {
            [self] (handle: Int) -> Int in
            MainActor.assumeIsolated({
                guard let iframe: ElementRef = element(handle), iframe.tag == "iframe" else { return Self.notAnIframe }
                return iframe.frame?.windowID ?? Self.noWindow
            })
        })

        // HTML §7.2.1.3.3: a page gets the global object of another one only when both have the same
        // origin now.
        functions.define("_windowScope", {
            [self] (id: Int) -> ScriptValue in
            MainActor.assumeIsolated({
                guard let reader: Frame = frame(), let window: Frame = window(id), window.origin.isSameOrigin(as: reader.origin) else {
                    return .undefined
                }
                return .scope(of: window.openScripts().engine)
            })
        })

        functions.define("_adoptNode", {
            [self] (id: Int, handle: Int) -> [Int] in
            MainActor.assumeIsolated({
                guard let target: Frame = frame(), let source: Frame = window(id), source !== target, source.origin.isSameOrigin(as: target.origin),
                    let node: UInt32 = UInt32(exactly: handle)
                else { return [] }
                return target.adopt(NodeID(raw: node), from: source).flatMap({ [Int($0.old.raw), Int($0.new.raw)] })
            })
        })

        functions.define("_frameElement", {
            [self] () -> Int in
            MainActor.assumeIsolated({ frame()?.links.element.map({ Int($0.raw) }) ?? -1 })
        })

        functions.define("_windowOrigin", {
            [self] () -> String in
            MainActor.assumeIsolated({ frame()?.origin.serialized ?? "null" })
        })
    }

    // MARK: - Actions

    private func registerActions(on functions: any ScriptFunctions) {
        functions.define("_postMessage", {
            [self] (id: Int, data: String, targetOrigin: String, ports: [Int]) -> Void in
            MainActor.assumeIsolated({
                guard let sender: Frame = frame(), let runtime: JSRuntime = sender.js, MessagePortStore.shared.send(ports, from: runtime) else { return }
                let message: WindowMessage = WindowMessage(data: data, origin: sender.origin, source: sender.windowID, ports: ports)
                sender.tab?.postMessage(message, to: id, targetOrigin: targetOrigin)
            })
        })

        // HTML §7.2.4: false stands for the SyntaxError of an address that cannot be read.
        functions.define("_navigateWindow", {
            [self] (id: Int, address: String, replacing: Bool) -> Bool in
            MainActor.assumeIsolated({
                guard let source: Frame = frame(), let target: Frame = window(id) else { return true }
                guard let url: WebURL = URLParts.resolve(address, base: source.baseURL?.toString() ?? "") else { return false }
                if source.mayNavigate(target) { target.navigate(to: url, replacing: replacing, by: source.navigationSource) }
                return true
            })
        })

        functions.define("_focusWindow", {
            [self] (id: Int) -> Void in
            MainActor.assumeIsolated({
                guard let source: Frame = frame(), let target: Frame = window(id), target.origin.isSameOrigin(as: source.origin) else { return }
                source.tab?.setFocusedFrame(target)
            })
        })
    }

    @MainActor
    private func window(_ id: Int) -> Frame? {
        return frame()?.tab?.frame(FrameID(raw: id))
    }
}
