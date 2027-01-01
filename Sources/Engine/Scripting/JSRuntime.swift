import Foundation

class JSRuntime: @unchecked Sendable {
    let engine: any ScriptEngine
    let messagePorts: MessagePortStore
    let workers: WorkerStore
    private var intervalTimes: [Int: DispatchSourceTimer] = [:]
    private weak var frame: Frame?
    private(set) var runningScripts: [NodeID?] = []
    var currentScript: NodeID? { runningScripts.last ?? nil }
    var watchesLayout: Bool = false

    init(frame: Frame, missingAPIs: MissingAPILog? = nil, calls: APICallLog? = nil, navigation: NavigationTiming? = nil) {
        let page: String = MainActor.assumeIsolated({ frame.url?.toString() ?? "" })
        let calls: APICallLog? = calls ?? APICallLog.ifEnabled(page: page)
        let log: MissingAPILog? = (missingAPIs ?? MissingAPILog.ifEnabled(page: page))?.alsoWriting(to: calls)
        self.frame = frame
        self.messagePorts = MainActor.assumeIsolated({ frame.tab?.messagePorts ?? MessagePortStore() })
        self.workers = MainActor.assumeIsolated({ frame.tab?.workers ?? WorkerStore() })
        self.engine = profiler.measure("jsc.context", {
            MainActor.assumeIsolated({ Self.makeEngine(for: frame, watching: log?.globalWatch) })
        })
        let source: String = profiler.measure("jsc.runtimeHead", { RuntimeScripts.pageSource(logs: Self.logs(missingAPIs: log, calls: calls)) })
        let scope: ScriptScope = ScriptScope(source: source)
        ScriptBasicsBridge(clock: PageClock(startingAt: navigation?.resource.request.start ?? Date())).register(on: scope)
        scope.define("_navigationRecord", { () -> ScriptValue in navigation?.scriptValue ?? .undefined })
        scope.define("_lastModified", { (isPage: Bool) -> String in ModificationDate.text(of: (isPage ? navigation?.lastModified : nil) ?? Date()) })
        profiler.measure("jsc.callbacks", { registerCallbacks(on: scope) })
        registerLogs(missingAPIs: log, calls: calls, on: scope)
        profiler.measure("jsc.runtime", { open(scope) })
        log?.start()
        StorageListeners.shared.add(ObjectIdentifier(self), { [weak self] (message: StorageMessage) -> Void in
            DispatchQueue.main.async(execute: { MainActor.assumeIsolated({ self?.hear(message) }) })
        })
    }

    // HTML §8.1.2.2: only frames of one origin can use each other's objects. Saka gives any other
    // frame an engine that cannot hold them.
    @MainActor
    private static func makeEngine(for frame: Frame, watching watch: GlobalWatch?) -> any ScriptEngine {
        let origin: DocumentOrigin = frame.origin
        let related: Frame? = frame.tab?.allFrames.first(where: { (other: Frame) -> Bool in
            other !== frame && other.js != nil && other.origin.isSameOrigin(as: origin)
        })
        if let related: Frame { return related.js.engine.makeRelated(watching: watch) }
        guard let tab: BrowserTab = frame.tab else { return PlatformServices.backend.makeScriptEngine(watching: watch) }
        return PlatformServices.backend.makePageEngine(in: tab.scriptGroup, watching: watch)
    }

    var isAttached: Bool { frame != nil }

    // HTML §7.3.3: a page that is no longer shown runs no more scripts, and what other frames still
    // hold of it must not reach the page that came after it.
    func detach() {
        frame = nil
        stopIntervals()
        MainActor.assumeIsolated({ messagePorts.closeAll(of: self) })
        BlobURLStore.shared.removeAll(of: self)
        MainActor.assumeIsolated({ workers.terminateAll(of: self) })
    }

    @MainActor
    func schedule(_ name: String, _ work: @escaping () -> Void) {
        guard let tab: BrowserTab = frame?.tab else { return }
        tab.taskRunner.scheduleTask(BrowserTask(name: name, priority: .low, measure: tab.browser?.measure, work))
    }

    @MainActor
    private var storageScope: StorageScope? {
        guard let frame: Frame, let origin: String = LocalStorage.origin(of: frame.origin.address) else { return nil }
        return StorageScope(origin: origin, tab: frame.tab.map({ ObjectIdentifier($0) }))
    }

    @MainActor
    private func hear(_ message: StorageMessage) {
        guard let scope: StorageScope = storageScope, scope.isShared(message.kind, with: message.scope) else { return }
        dispatchStorage(message.change, message.kind)
    }

    @MainActor
    private func announce(_ change: StorageChange, _ kind: StorageKind) {
        guard let scope: StorageScope = storageScope else { return }
        StorageListeners.shared.broadcast(StorageMessage(change: change, kind: kind, scope: scope, sender: ObjectIdentifier(self)))
    }

    func evaluate<T: ScriptArgument>(_ code: String) -> T? {
        return try? engine.evaluate(code)
    }

    // HTML §4.12.1.1 "execute the script element": currentScript is the script element
    // while it runs, then goes back to its old value, so a script started inside another
    // one (appendChild of a <script src>) hands it back to the outer script.
    func run(script: String, code: String, element: NodeID? = nil, source: String? = nil) {
        runningScripts.append(element)
        defer { runningScripts.removeLast() }
        report(script, { try engine.run(code, source: source) })
    }

    private func report(_ script: String, _ body: () throws -> Void) {
        guard isAttached else { return }
        do {
            try body()
        } catch let error as ScriptError {
            print(ScriptErrorReport(script: script, error: error).text)
        } catch {
            print("Script", script, "crashed:", error)
        }
    }

    private func call(_ name: String, _ arguments: [ScriptValue] = [], for script: String) {
        report(script, { try engine.call(name, arguments) })
    }

    func dispatchEvent(type: String, el: DOMRef) -> Bool {
        var runsDefault: Bool = false
        report("\(type) event", { runsDefault = try engine.call("dispatchInput", [getHandle(el).scriptValue, type.scriptValue]) })
        return !runsDefault
    }

    func runAnimationFrameCallbacks() {
        call("runAnimationFrame", for: "raf")
    }

    func dispatchMouse(_ event: PageMouseEvent, to node: NodeID, isTrusted: Bool = true) -> Bool {
        guard isAttached, let handle: Int = frame.map({ (frame: Frame) -> Int in MainActor.assumeIsolated({ getHandle(frame.dom.ref(node)) }) }) else { return false }
        var runsDefault: Bool = true
        report("\(event.type) event", { runsDefault = try engine.call("sendMouse", [handle.scriptValue, event.scriptValue, isTrusted.scriptValue]) })
        return !runsDefault
    }

    func crossMouse(from left: NodeID?, to entered: NodeID?, _ event: PageMouseEvent) {
        guard isAttached, let frame else { return }
        let handles: [Int] = MainActor.assumeIsolated({ [left, entered].map({ (node: NodeID?) -> Int in node.map({ getHandle(frame.dom.ref($0)) }) ?? -1 }) })
        call("crossMouse", [handles[0].scriptValue, handles[1].scriptValue, event.scriptValue], for: "mouse event")
    }

    func dispatchKey(_ event: PageKeyEvent, to node: NodeID) -> Bool {
        guard isAttached, let handle: Int = frame.map({ (frame: Frame) -> Int in MainActor.assumeIsolated({ getHandle(frame.dom.ref(node)) }) }) else { return false }
        var runsDefault: Bool = true
        report("\(event.kind.rawValue) event", { runsDefault = try engine.call("sendKey", [handle.scriptValue, event.scriptValue]) })
        return !runsDefault
    }

    func dispatchTyping(in element: DOMRef) {
        call("dispatchTyping", [getHandle(element).scriptValue], for: "input event")
    }

    func dispatchChange(of element: DOMRef) {
        call("dispatchChange", [getHandle(element).scriptValue], for: "change event")
    }

    func dispatchSubmit(_ form: DOMRef, submitter: DOMRef?) -> Bool {
        var runsDefault: Bool = false
        report("submit event", { runsDefault = try engine.call("dispatchSubmit", handles(form, submitter)) })
        return !runsDefault
    }

    private func handles(_ form: DOMRef, _ submitter: DOMRef?) -> [ScriptValue] {
        return [getHandle(form).scriptValue, (submitter.map({ getHandle($0) }) ?? -1).scriptValue]
    }

    func updateMediaQueries() {
        call("updateMediaQueries", for: "media queries")
    }

    func updateResizeObservers() {
        call("updateResizeObservers", for: "ResizeObserver")
    }

    func updateIntersectionObservers() {
        call("updateIntersectionObservers", for: "IntersectionObserver")
    }

    @MainActor
    func dispatchPopState() {
        call("historyMoved", for: "popstate event")
    }

    @MainActor
    func dispatchHashChange(from old: WebURL, to new: WebURL) {
        schedule("hashchange", { [weak self] in
            guard let self, isAttached else { return }
            call("hashChanged", [.object(["oldURL": .string(old.toString()), "newURL": .string(new.toString())])], for: "hashchange event")
        })
    }

    func submittedEntries(of form: DOMRef, submitter: DOMRef?) -> String {
        var entries: String = ""
        report("formdata event", { entries = try engine.call("submittedEntries", handles(form, submitter)) })
        return entries
    }

    func stylesheetText(of element: DOMRef) -> String? {
        var text: String? = ""
        report("stylesheet", { text = try engine.call("sheetText", [getHandle(element).scriptValue]) })
        return text
    }

    func adoptedStylesheets(of tree: DOMRef) -> String {
        var text: String = ""
        report("stylesheet", { text = try engine.call("adoptedSheetText", [getHandle(tree).scriptValue]) })
        return text
    }

    func updateScreenOrientation() {
        call("updateScreenOrientation", for: "screen orientation")
    }

    func dispatchVisibilityChange() {
        call("dispatchVisibilityChange", for: "visibilitychange event")
    }

    func dispatchMessage(_ message: WindowMessage) {
        call("dispatchMessage", [message.scriptValue], for: "message event")
    }

    func dispatchPortMessage(_ message: PortMessage, to id: Int) {
        let content: ScriptValue = .object(["data": message.data.scriptValue, "ports": message.ports.scriptValue])
        call("dispatchPortMessage", [id.scriptValue, content], for: "message event")
    }

    func dispatchWorker(_ event: String, _ value: ScriptValue, to id: Int) {
        call("dispatchWorker", [event.scriptValue, id.scriptValue, value], for: "worker \(event)")
    }

    func addResource(_ timing: ResourceTiming) {
        guard isAttached else { return }
        call("addResource", [timing.scriptValue], for: "resource timing")
    }

    func openBlankDocument() {
        call("openBlankDocument", for: "about:blank")
    }

    func rememberFrames() {
        call("rememberPages", for: "rememberFrames")
    }

    func defineFrames() {
        call("defineFrames", for: "defineFrames")
    }

    func dispatchStorage(_ change: StorageChange, _ kind: StorageKind) {
        call("dispatchStorage", [change.scriptValue, kind.rawValue.scriptValue], for: "storage event")
    }

    func dispatchLoad(_ element: DOMRef) {
        dispatchResourceEvent("load", element)
    }

    func dispatchError(_ element: DOMRef) {
        dispatchResourceEvent("error", element)
    }

    private func dispatchResourceEvent(_ type: String, _ element: DOMRef) {
        call("dispatchResourceEvent", [getHandle(element).scriptValue, type.scriptValue], for: "\(type) event")
    }

    func finishParsing() {
        call("finishParsing", for: "readystatechange event")
    }

    func announceParsed() {
        call("announceParsed", for: "DOMContentLoaded event")
    }

    func finishLoading() {
        call("finishLoading", for: "load event")
    }

    private func getHandle(_ node: DOMRef) -> Int {
        return Int(node.id.raw)
    }

    private func nodeID(_ handle: Int) -> NodeID? {
        return MainActor.assumeIsolated({
            guard let frame, let raw: UInt32 = UInt32(exactly: handle), frame.dom.contains(NodeID(raw: raw)) else { return nil }
            return NodeID(raw: raw)
        })
    }

    func sweepNodes() {
        report("node sweep", {
            let reachable: [Int] = try engine.call("sweepNodes")
            MainActor.assumeIsolated({ frame?.releaseRemovedNodes(keeping: reachable.compactMap({ nodeID($0) })) })
        })
    }

    private func registerNodeStore(on functions: any ScriptFunctions) {
        functions.define("_treeRoots", {
            [weak self] (handles: [Int]) -> [Int] in
            guard let self, let frame = self.frame else { return [] }
            return MainActor.assumeIsolated({
                handles.map({ (handle: Int) -> Int in
                    guard let id: NodeID = self.nodeID(handle) else { return -1 }
                    return Int(frame.dom.holdingRoot(of: id).raw)
                })
            })
        })

        functions.define("_scheduleNodeSweep", {
            [weak self] () -> Void in
            Task { @MainActor in
                self?.sweepNodes()
            }
        })
    }

    @MainActor
    private func textContent(of node: DOMRef) -> String {
        if let text = node.text { return text.text }
        return node.children.map({ self.textContent(of: $0) }).joined()
    }

    @MainActor
    private static func attributeChanged(_ attr: String, of id: NodeID, in frame: Frame) {
        let ref: DOMRef = frame.dom.ref(id)
        LayoutInvalidation.attributesChanged(ref)
        if attr == "src", frame.dom.tag(of: id) == "iframe" {
            frame.iframeSourceChanged(id)
        }
        if frame.dom.tag(of: id) == "img" {
            if attr.lowercased() == "src" { frame.imageSourceChanged(id) }
            if attr.lowercased() == "loading" { frame.imageLoadingChanged(id) }
        }
        if attr.lowercased() == "media", frame.touchesStylesheets(ref) {
            frame.reloadStylesheets()
        }
        // HTML §4.12.5 "set bitmap dimensions": this empties the canvas, also when the size stays the same.
        if ["width", "height"].contains(attr.lowercased()), let context: CanvasRenderingContext2D = ref.element?.canvasContext {
            let size: (width: CGFloat, height: CGFloat) = canvasContentSize(attributes: ref.element?.attributes ?? [:])
            context.reset(width: size.width, height: size.height)
        }
        frame.noteStyleInvalidation("style.invalidate.js.attribute")
        frame.setNeedsStyleSubtree(ref)
    }

    @MainActor
    private func handles(matching selectorText: String, in nodes: some Collection<DOMRef>, scope: NodeID) -> [Int] {
        guard let frame: Frame, !nodes.isEmpty else { return [] }
        let dom: DOMTree = frame.dom
        let list: [any CSSSelector] = (try? CSSParser(selectorText).selectorList()) ?? []
        var snapshot: StyleSnapshot = frame.querySnapshot()
        let pageRoot: Int = snapshot.root
        if list.contains(where: { $0.readsValidity }) { fillValidity(&snapshot, from: dom) }
        let hasSelectors: [HasSelector] = list.flatMap({ $0.hasSelectors })
        if !hasSelectors.isEmpty, let top: Int = snapshot.index(of: dom.treeRoot(of: scope)) {
            snapshot.root = top
            fillHas(&snapshot, selectors: hasSelectors)
        }
        let start: NodeID? = dom.isDocument(scope) ? dom.children(of: scope).first(where: { dom.isElement($0) }) : scope
        snapshot.root = start.flatMap({ snapshot.index(of: $0) }) ?? pageRoot
        return nodes.compactMap({ (node: DOMRef) -> Int? in
            guard let index: Int = snapshot.index(of: node.id), list.contains(where: { $0.matches(snapshot, index) }) else { return nil }
            return getHandle(node)
        })
    }

    // HTML §13.4 "parsing HTML fragments": inside a raw text element, such as a script, markup is
    // plain text.
    @MainActor
    private func setMarkup(_ markup: String, of id: NodeID, in dom: DOMTree, context: NodeID? = nil) {
        if dom.holdsRawText(context ?? id) {
            dom.setChildren(markup.isEmpty ? [] : [dom.createText(markup)], of: id)
            return
        }
        let element: String? = dom.fragment(context ?? id)?.template == nil ? dom.tag(of: context ?? id) : "template"
        let parsed: DOMTree = HTMLParser(fragment: markup, context: element, isScripting: dom.ownerDocument(of: context ?? id) == nil).parse()
        let body: NodeID? = parsed.children(of: parsed.root).first(where: { parsed.tag(of: $0) == "body" })
        dom.setChildren([], of: id)
        for child in body.map({ parsed.children(of: $0) }) ?? [] {
            dom.cloneSubtree(parsed, child, into: id)
        }
        if let body: NodeID, !parsed.side.embeds.forms.owners.isEmpty {
            let copies: [NodeID] = treeToList(dom.ref(id)).map({ $0.id })
            dom.noteForms(of: Array(zip(treeToList(parsed.ref(body)).map({ $0.id }), copies)).map({ (old: $0.0, new: $0.1) }), from: parsed)
        }
    }

    private func registerCallbacks(on functions: any ScriptFunctions) {
        registerNodeStore(on: functions)

        functions.define("_reportException", {
            [write = ScriptOutput.write] (script: String, message: String, stack: String?) -> Void in
            write(ScriptErrorReport(script: script, error: ScriptError(message: message, stack: stack)).text)
        })

        functions.define("_querySelectorAll", {
            [weak self] (selectorText: String) -> [Int] in
            guard let self, let frame = self.frame else { return [] }
            return MainActor.assumeIsolated({ self.handles(matching: selectorText, in: treeToList(frame.nodes), scope: frame.dom.root) })
        })

        functions.define("_querySelectorAllInside", {
            [weak self] (handle: Int, selectorText: String) -> [Int] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [] }
            return MainActor.assumeIsolated({
                self.handles(matching: selectorText, in: treeToList(frame.dom.ref(id)).dropFirst(), scope: id)
            })
        })

        functions.define("_documentElementsByTagName", {
            [weak self] (name: String) -> [Int] in
            guard let self, let frame = self.frame else { return [] }
            return MainActor.assumeIsolated({
                let root: NodeID = frame.dom.root
                let matchesRoot: Bool = name == "*" || frame.dom.tag(of: root) == name.lowercased()
                let found: [NodeID] = (matchesRoot ? [root] : []) + frame.dom.descendants(of: root, tag: name)
                return found.map({ self.getHandle(frame.dom.ref($0)) })
            })
        })

        functions.define("_getElementsByTagName", {
            [weak self] (handle: Int, name: String) -> [Int] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [] }
            return MainActor.assumeIsolated({
                frame.dom.descendants(of: id, tag: name).map({ self.getHandle(frame.dom.ref($0)) })
            })
        })

        functions.define("_documentElementsByClassName", {
            [weak self] (names: String) -> [Int] in
            guard let self, let frame = self.frame else { return [] }
            return MainActor.assumeIsolated({
                frame.dom.elements(withClasses: names, among: [frame.dom.root]).map({ self.getHandle(frame.dom.ref($0)) })
            })
        })

        functions.define("_getElementsByClassName", {
            [weak self] (handle: Int, names: String) -> [Int] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [] }
            return MainActor.assumeIsolated({
                frame.dom.elements(withClasses: names, among: frame.dom.children(of: id)).map({ self.getHandle(frame.dom.ref($0)) })
            })
        })

        functions.define("_getNonce", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated({ frame.dom.nonce(of: id) })
        })

        functions.define("_setNonce", {
            [weak self] (handle: Int, value: String) -> Void in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return }
            MainActor.assumeIsolated({ frame.dom.setNonce(value, of: id) })
        })

        functions.define("_elementByID", {
            [weak self] (wanted: String) -> Int in
            guard let self, let frame = self.frame, !wanted.isEmpty else { return -1 }
            return MainActor.assumeIsolated({
                let dom: DOMTree = frame.dom
                let found: NodeID? = dom.attribute("id", of: dom.root) == wanted ? dom.root : dom.element(withID: wanted, in: dom.root)
                return found.map({ self.getHandle(dom.ref($0)) }) ?? -1
            })
        })

        functions.define("_elementByIDInside", {
            [weak self] (handle: Int, wanted: String) -> Int in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle), !wanted.isEmpty else { return -1 }
            return MainActor.assumeIsolated({
                return frame.dom.element(withID: wanted, in: id).map({ self.getHandle(frame.dom.ref($0)) }) ?? -1
            })
        })

        functions.define("_getIDs", {
            [weak self] () -> [String: Int] in
            guard let self, let frame = self.frame else { return [:] }
            return MainActor.assumeIsolated({
                var result: [String: Int] = [:]
                for node in treeToList(frame.nodes) {
                    guard let el = node.element,
                        let id = el.attributes["id"]
                    else { continue }
                    result[id] = self.getHandle(node)
                }
                return result
            })
        })

        functions.define("_getAttribute", {
            [weak self] (handle: Int, attr: String) -> String? in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return nil }
            return MainActor.assumeIsolated({ frame.dom.attribute(attr, of: id) })
        })

        functions.define("_hasAttribute", {
            [weak self] (handle: Int, attr: String) -> Bool in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return false }
            return MainActor.assumeIsolated { frame.dom.attribute(attr, of: id) != nil }
        })

        functions.define("_setAttribute", {
            [weak self] (handle: Int, attr: String, value: String) -> Void in
            MainActor.assumeIsolated({
                guard let self, let frame = self.frame,
                    let id = self.nodeID(handle),
                    frame.dom.isElement(id)
                else { return }
                let gainsSource: Bool = attr == "src" && frame.dom.attribute(attr, of: id) == nil
                frame.dom.setAttribute(attr, value, of: id)
                frame.attributeChanged(attr, of: id)
                if attr == "async" { frame.setForcedAsync(false, of: id) }
                Self.attributeChanged(attr, of: id, in: frame)
                // HTML §4.12.1: a connected script also starts when it gets a src it did not have.
                if gainsSource, frame.dom.tag(of: id) == "script" {
                    frame.runNewScripts(in: frame.dom.ref(id))
                }
            })
        })

        functions.define("_removeAttribute", {
            [weak self] (handle: Int, attr: String) -> Void in
            MainActor.assumeIsolated({
                guard let self, let frame = self.frame,
                    let id = self.nodeID(handle),
                    frame.dom.attribute(attr, of: id) != nil
                else { return }
                frame.dom.removeAttribute(attr, of: id)
                Self.attributeChanged(attr, of: id, in: frame)
            })
        })

        functions.define("_attributes", {
            [weak self] (handle: Int) -> [String: String] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [:] }
            return MainActor.assumeIsolated({ frame.dom.attributes(of: id) ?? [:] })
        })

        functions.define("_getCookie", {
            [weak self] () -> String in
            guard let self, let frame = self.frame else { return "" }
            guard let url: WebURL = MainActor.assumeIsolated({ frame.origin.address }), !url.host.isEmpty else { return "" }
            let initiator: RequestInitiator = MainActor.assumeIsolated({ frame.initiator })
            var result: String = ""
            let semaphore: DispatchSemaphore = DispatchSemaphore(value: 0)
            Task {
                result = await CookieJar.shared.scriptCookies(for: url, by: initiator)
                semaphore.signal()
            }
            semaphore.wait()
            return result
        })

        functions.define("_setCookie", {
            [weak self] (cookieStr: String) -> Void in
            guard let self, let frame = self.frame else { return }
            guard let url: WebURL = MainActor.assumeIsolated({ frame.origin.address }), !url.host.isEmpty else { return }
            let initiator: RequestInitiator = MainActor.assumeIsolated({ frame.initiator })
            let semaphore: DispatchSemaphore = DispatchSemaphore(value: 0)
            Task {
                await CookieJar.shared.receiveFromScript(cookieStr, page: url, by: initiator)
                semaphore.signal()
            }
            semaphore.wait()
        })

        functions.define("_currentScript", {
            [weak self] () -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated {
                guard let id: NodeID = self.currentScript, frame.dom.shadowRoot(around: id) == nil else { return -1 }
                return self.getHandle(frame.dom.ref(id))
            }
        })

        registerNodeTraversal(on: functions)

        functions.define("_serializeInner", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated({
                return HTMLSerializer.inner(of: frame.dom.ref(id))
            })
        })

        functions.define("_serializeOuter", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated({ HTMLSerializer.markup(of: frame.dom.ref(id)) })
        })

        functions.define("_getTextContent", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated({ self.textContent(of: frame.dom.ref(id)) })
        })

        functions.define("_setTextContent", {
            [weak self] (handle: Int, value: String) -> Void in
            MainActor.assumeIsolated({
                guard let self, let frame = self.frame,
                    let id = self.nodeID(handle), frame.dom.canHaveChildren(id)
                else { return }
                _ = frame.replaceChildren(of: id, with: value.isEmpty ? [] : [frame.dom.createText(value)])
            })
        })

        functions.define("_innerHTML", {
            [weak self] (handle: Int, s: String) -> Void in
            MainActor.assumeIsolated({
                guard let self, let frame = self.frame,
                    let id = self.nodeID(handle), frame.dom.canHaveChildren(id)
                else { return }
                let ref: DOMRef = frame.dom.ref(id)
                let replacedSheets: Bool = frame.touchesStylesheets(ref)
                self.setMarkup(s, of: id, in: frame.dom)
                frame.skipScripts(in: ref)
                frame.loadNewImages(in: id)
                LayoutInvalidation.childrenChanged(ref)
                frame.markStructureChanged()
                frame.runNewScripts(in: ref)
                if replacedSheets || frame.touchesStylesheets(ref) {
                    frame.reloadStylesheets()
                }
                frame.syncIframes()
                frame.setNeedsStyle(ref)
            })
        })

        functions.define("_parseMarkup", {
            [weak self] (handle: Int, markup: String, mayRunScripts: Bool) -> Int in
            guard let self, let frame = self.frame, let context: NodeID = self.nodeID(handle) else { return -1 }
            return MainActor.assumeIsolated({
                let fragment: NodeID = frame.dom.createFragment(DOMFragmentData())
                self.setMarkup(markup, of: fragment, in: frame.dom, context: context)
                if !mayRunScripts { frame.skipScripts(in: frame.dom.ref(fragment)) }
                if frame.dom.ownerDocument(of: context) == nil { frame.loadNewImages(in: fragment) }
                return self.getHandle(frame.dom.ref(fragment))
            })
        })

        functions.define("_treeRevision", {
            [weak self] () -> Int in
            return MainActor.assumeIsolated({ self?.frame.map({ Int($0.dom.treeRevision) }) ?? -1 })
        })

        functions.define("_domRevision", {
            [weak self] () -> Int in
            return MainActor.assumeIsolated({ self?.frame.map({ Int($0.dom.revision) }) ?? -1 })
        })

        functions.define("_children", {
            [weak self] (handle: Int) -> [Int] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [] }
            return MainActor.assumeIsolated({
                return frame.dom.children(of: id)
                    .filter({ frame.dom.isElement($0) })
                    .map({ self.getHandle(frame.dom.ref($0)) })
            })
        })

        functions.define("_createElement", {
            [weak self] (tag: String) -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated {
                // DOM §4.5 "createElement": an HTML document stores the name in lowercase.
                let id: NodeID = frame.dom.createElement(tag: tag.lowercased(), attributes: [:])
                if frame.dom.tag(of: id) == "script" { frame.setForcedAsync(true, of: id) }
                return self.getHandle(frame.dom.ref(id))
            }
        })

        functions.define("_createText", {
            [weak self] (data: String) -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({ self.getHandle(frame.dom.ref(frame.dom.createText(data))) })
        })

        functions.define("_createComment", {
            [weak self] (data: String) -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({ self.getHandle(frame.dom.ref(frame.dom.createComment(data))) })
        })

        registerNodeEdits(on: functions)
        registerGeometry(on: functions)
        registerImages(on: functions)
        MediaQueryBridge(frame: { [weak self] in self?.frame }).register(on: functions)

        functions.define("_requestAnimationFrame", {
            [weak self] () -> Void in
            guard let frame = self?.frame else { return }
            MainActor.assumeIsolated({
                guard let tab = frame.tab, tab.browser?.activeTab === tab else { return }
                tab.browser?.setNeedsAnimationFrame(tab)
            })
        })

        functions.define("__allowsEventHandler", {
            [weak self] (handle: Int, code: String) -> Bool in
            guard let self, let frame = self.frame, let id = self.nodeID(handle) else { return false }
            return MainActor.assumeIsolated({ frame.allowsInline(code, as: .eventHandler, by: id) })
        })

        functions.define("__allowsStringCompilation", {
            [weak self] () -> Bool in
            guard let self, let frame = self.frame else { return false }
            return MainActor.assumeIsolated({ frame.allowsStringCompilation(by: self.currentScript) })
        })

        functions.define("_allowsTrustedTypePolicy", {
            [weak self] (name: String, isTaken: Bool) -> Bool in
            guard let self, let frame = self.frame else { return false }
            return MainActor.assumeIsolated({ frame.allowsTrustedTypePolicy(name, isTaken: isTaken, by: self.currentScript) })
        })

        functions.define("__runTimerCode", {
            [weak self] (code: String) -> Void in
            guard let self else { return }
            let source: String? = MainActor.assumeIsolated({ self.frame?.url?.toString() })
            self.run(script: "timer string", code: code, source: source)
        })

        functions.define("__setTimeout", {
            [weak self] (handle: Int, time: Double) -> Void in
            let delay: Double = time / 1000.0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                Task { @MainActor in
                    guard let self, let frame = self.frame, let tab = frame.tab else { return }
                    let task: BrowserTask = BrowserTask(
                        name: "runSetTimeout", priority: .low, measure: tab.browser?.measure
                    ) {
                        guard frame.js === self else { return }
                        self.call("runTimeout", [handle.scriptValue], for: "setTimeout")
                    }
                    tab.taskRunner.scheduleTask(task)
                }
            }
        })

        functions.define("__setInterval", {
            [weak self] (handle: Int, time: Double) -> Void in
            guard let self else { return }
            let interval: Double = time / 1000.0
            let timer: any DispatchSourceTimer = DispatchSource.makeTimerSource(queue: .main)
            timer.schedule(deadline: .now() + interval, repeating: interval)
            timer.setEventHandler(handler: { [weak self] in
                Task { @MainActor in
                    guard let self, let frame = self.frame, let tab = frame.tab, tab.browser?.activeTab === tab else { return }
                    let task: BrowserTask = BrowserTask(
                        name: "runSetInterval", priority: .low, measure: tab.browser?.measure
                    ) {
                        guard frame.js === self else { return }
                        self.call("runInterval", [handle.scriptValue], for: "setInterval")
                    }
                    tab.taskRunner.scheduleTask(task)
                }
            })
            timer.resume()
            self.intervalTimes[handle] = timer
        })

        functions.define("__clearInterval", {
            [weak self] (handle: Int) -> Void in
            guard let self else { return }
            if let timer = self.intervalTimes[handle] {
                timer.setEventHandler(handler: nil)
                timer.cancel()
                self.intervalTimes.removeValue(forKey: handle)
            }
        })

        functions.define("_setScrollTop", {
            [weak self] (handle: Int, value: Double) -> Void in
            MainActor.assumeIsolated({
                guard let self, let id = self.nodeID(handle),
                    let frame = self.frame, frame.dom.isElement(id)
                else { return }
                frame.dom.setScrollOffset(CGFloat(value), of: id)
                frame.setNeedsPaint()
            })
        })

        functions.define("_focusElement", {
            [weak self] (handle: Int) -> Void in
            MainActor.assumeIsolated({
                guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
                else { return }
                let ref: DOMRef = frame.dom.ref(id)
                guard isFocusable(ref) else { return }
                frame.focusElement(ref.element)
            })
        })

        functions.define("_blurElement", {
            [weak self] (handle: Int) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({
                if frame.focus == id { frame.blur() }
            })
        })

        registerStyles(on: functions)
        registerStylesheets(on: functions)
        registerMouse(on: functions)
        registerForms(on: functions)

        functions.define("_getLocationHref", {
            [weak self] () -> String in
            MainActor.assumeIsolated({ self?.frame?.url?.toString() ?? "" })
        })

        functions.define("_baseURL", {
            [weak self] () -> String in
            MainActor.assumeIsolated({ self?.frame?.baseURL?.toString() ?? "" })
        })

        functions.define("_setLocationHref", {
            [weak self] (raw: String) -> Void in
            MainActor.assumeIsolated({ self?.frame?.navigateToLocation(raw) })
        })

        functions.define("_reload", {
            [weak self] () -> Void in
            MainActor.assumeIsolated({
                guard let frame = self?.frame else { return }
                frame.tab?.reload(frame)
            })
        })

        HistoryBridge(frame: { [weak self] in self?.frame }).register(on: functions)
        DocumentBridge(frame: { [weak self] in self?.frame }, node: { [weak self] in self?.nodeID($0) }).register(on: functions)
        ValidationBridge(frame: { [weak self] in self?.frame }, node: { [weak self] in self?.nodeID($0) })
            .register(on: functions, handle: { [weak self] in self?.getHandle($0) ?? -1 })
        LayoutObserverBridge(frame: { [weak self] in self?.frame }, node: { [weak self] in self?.nodeID($0) }).register(on: functions)

        WindowBridge(
            frame: { [weak self] in self?.frame },
            element: { [weak self] handle in
                guard let self, let frame = self.frame, let id = self.nodeID(handle) else { return nil }
                return frame.dom.ref(id).element
            }
        ).register(on: functions)

        MessagePortBridge(owner: { [weak self] in self.flatMap({ $0.isAttached ? $0 : nil }) }).register(on: functions)

        BlobURLBridge(page: { [weak self] in
            guard let self, let frame = self.frame else { return nil }
            return (self, MainActor.assumeIsolated({ frame.origin }))
        }).register(on: functions)

        WorkerBridge(page: { [weak self] in
            guard let self, let frame = self.frame else { return nil }
            return (self, frame)
        }).register(on: functions)

        StorageBridge(
            functions: functions,
            frame: { [weak self] in self?.frame },
            announce: { [weak self] change, kind in self?.announce(change, kind) }
        ).register()

        ScriptRequestBridge(host: self).register(on: functions)
        CryptoBridge(host: { [weak self] in self }, isSecure: { [weak self] () -> Bool in
            MainActor.assumeIsolated({ self?.frame?.isSecureContext ?? false })
        }).register(on: functions)

        SelectBridge(frame: { [weak self] in self?.frame }, nodeID: { [weak self] (handle: Int) -> NodeID? in self?.nodeID(handle) }).register(on: functions)

        CanvasBridge(
            functions: functions,
            elementForHandle: { [weak self] handle in
                guard let self, let frame = self.frame,
                    let id = self.nodeID(handle)
                else { return nil }
                return frame.dom.ref(id).element
            },
            requestPaint: { [weak self] in self?.frame?.setNeedsPaint() }
        ).register()
    }

    private func registerForms(on functions: any ScriptFunctions) {
        functions.define("_submitForm", {
            [weak self] (handle: Int) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({ frame.dom.ref(id).element.map({ frame.submit($0, by: nil) }) })
        })
        functions.define("_formEntries", {
            [weak self] (handle: Int, submitter: Int) -> FormEntries in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return FormEntries() }
            return MainActor.assumeIsolated({ frame.dom.ref(id).element.map({ FormEntries(form: $0, submitter: self.nodeID(submitter)) }) ?? FormEntries() })
        })
        functions.define("_requestSubmit", {
            [weak self] (handle: Int, submitter: Int) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({
                guard frame.dom.isConnected(id), let form: ElementRef = frame.dom.ref(id).element else { return }
                frame.requestSubmit(form, by: self.nodeID(submitter).flatMap({ frame.dom.ref($0).element }))
            })
        })
        functions.define("_formOf", {
            [weak self] (handle: Int) -> Int in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return -1 }
            return MainActor.assumeIsolated({ frame.dom.form(of: id).map({ self.getHandle(frame.dom.ref($0)) }) ?? -1 })
        })
        functions.define("_fieldsOf", {
            [weak self] (handle: Int) -> [Int] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [] }
            return MainActor.assumeIsolated({ frame.dom.fields(of: id).map({ self.getHandle(frame.dom.ref($0)) }) })
        })
        functions.define("_supportsDeclaration", { (name: String, value: String) -> Bool in DeclarationSupport.supports(name, value) })
        functions.define("_supportsCondition", { (text: String) -> Bool in SupportsCondition.evaluate(text) ?? false })
        functions.define("_attributeNameText", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.dom.element(id)?.list.names.joined(separator: "\n") ?? "" })
        })
    }

    private func registerStyles(on functions: any ScriptFunctions) {
        functions.define("_skipsContents", {
            [weak self] (handle: Int, countsAncestors: Bool) -> Bool in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return false }
            return MainActor.assumeIsolated({ frame.dom.skipsContents(id) || countsAncestors && frame.dom.isSkipped(id) })
        })
        functions.define("_styleNames", {
            () -> String in
            return (StyleText.longhands + StyleText.shorthands + StyleText.writeOnly).joined(separator: " ")
        })
        functions.define("_computedStyleNames", { () -> String in StyleText.longhands.joined(separator: " ") })
        functions.define("_computedStyle", {
            [weak self] (handle: Int, name: String) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.resolvedStyle(name, of: id) })
        })

        functions.define("_styleValue", { (text: String, name: String) -> String in InlineStyle(text).value(name) })
        functions.define("_isStyleImportant", { (text: String, name: String) -> Bool in InlineStyle(text).isImportant(name) })
        functions.define("_styleNamesIn", { (text: String) -> String in InlineStyle(text).names.joined(separator: " ") })
        functions.define("_styleText", { (text: String) -> String in InlineStyle(text).text })
        functions.define("_styleWith", {
            (text: String, name: String, value: String, isImportant: Bool) -> String in
            var style: InlineStyle = InlineStyle(text)
            style.set(name, value, isImportant: isImportant)
            return style.text
        })
        functions.define("_setInlineStyle", {
            [weak self] (handle: Int, name: String, value: String, isImportant: Bool) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({
                frame.changeInlineStyle(of: id, { (style: inout InlineStyle) in style.set(name, value, isImportant: isImportant) })
            })
        })
    }

    private func registerStylesheets(on functions: any ScriptFunctions) {
        functions.define("_stylesheetVersion", {
            [weak self] () -> String in
            return MainActor.assumeIsolated({ self?.frame?.stylesheetVersion ?? "" })
        })
        functions.define("_stylesheetSource", {
            [weak self] (handle: Int) -> String? in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return nil }
            return MainActor.assumeIsolated({ frame.scriptStylesheet(of: id)?.source })
        })
        functions.define("_isStylesheetReadable", {
            [weak self] (handle: Int) -> Bool in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return false }
            return MainActor.assumeIsolated({ frame.scriptStylesheet(of: id)?.isReadable ?? false })
        })
        functions.define("_noteSheetEdit", {
            [weak self] (handle: Int) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({ frame.stylesheetEdited(id) })
        })
    }

    private func registerMouse(on functions: any ScriptFunctions) {
        functions.define("_clickElement", {
            [weak self] (handle: Int) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({ frame.clickFromScript(id) })
        })
        functions.define("_isChecked", {
            [weak self] (handle: Int) -> Bool in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return false }
            return MainActor.assumeIsolated({ frame.dom.isChecked(id) })
        })
        functions.define("_setChecked", {
            [weak self] (handle: Int, isChecked: Bool) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({
                guard let element: ElementRef = frame.dom.ref(id).element else { return }
                frame.setChecked(isChecked, of: element)
            })
        })
        functions.define("_boxSizes", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [0, 0, 0, 0, 0, 0] }
            return MainActor.assumeIsolated({ frame.boxSizes(of: id).map({ Double($0).rounded() }) })
        })
        functions.define("_devicePixelRatio", {
            [weak self] () -> Double in
            return MainActor.assumeIsolated({ self?.frame?.devicePixelRatio ?? 1 })
        })
        functions.define("_screenSizes", {
            [weak self] () -> [Double] in
            return MainActor.assumeIsolated({ (self?.frame?.screenSizes ?? [0, 0, 0, 0]).map({ Double($0).rounded() }) })
        })
    }

    private func registerImages(on functions: any ScriptFunctions) {
        // HTML §4.8.3: whether the image is complete, and its natural size.
        functions.define("_imageState", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [0, 0, 0] }
            return MainActor.assumeIsolated({ frame.imageState(of: id) })
        })
        functions.define("_imageAddress", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.state.document.resources.images.requests.pairs[id]?.current.url?.toString() ?? "" })
        })
        functions.define("_imageBox", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [] }
            return MainActor.assumeIsolated({ frame.contentSize(of: id).map({ [Double($0.width).rounded(), Double($0.height).rounded()] }) ?? [] })
        })
        functions.define("_loadingImages", {
            [weak self] () -> [Int] in
            return MainActor.assumeIsolated({ self?.frame?.state.document.resources.images.requests.loading.map({ Int($0.raw) }) ?? [] })
        })
    }

    private func registerGeometry(on functions: any ScriptFunctions) {
        functions.define("_boundingRect", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [0, 0, 0, 0] }
            return MainActor.assumeIsolated({
                guard let rect: Rect = frame.boundingRect(of: id) else { return [0, 0, 0, 0] }
                return [Double(rect.left), Double(rect.top), Double(rect.right - rect.left), Double(rect.bottom - rect.top)]
            })
        })

        functions.define("_scrollIntoView", {
            [weak self] (handle: Int, alignment: String, isSmooth: Bool, stopsAtNearest: Bool) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle), let alignment: ScrollAlignment = ScrollAlignment(rawValue: alignment) else { return }
            MainActor.assumeIsolated({ frame.scrollIntoView(id, Frame.ScrollIntoView(alignment: alignment, isSmooth: isSmooth, stopsAtNearest: stopsAtNearest)) })
        })

        functions.define("_clientRects", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [] }
            return MainActor.assumeIsolated({
                frame.clientRects(of: id).flatMap({ [Double($0.left), Double($0.top), Double($0.right - $0.left), Double($0.bottom - $0.top)] })
            })
        })

        functions.define("_textRects", {
            [weak self] (handle: Int, start: Int, end: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle), start <= end else { return [] }
            return MainActor.assumeIsolated({
                frame.textRects(of: id, in: start..<end).flatMap({ [Double($0.left), Double($0.top), Double($0.right - $0.left), Double($0.bottom - $0.top)] })
            })
        })

        functions.define("_windowGeometry", {
            [weak self] () -> [Double] in
            guard let self, let frame = self.frame else { return [0, 0, 0, 0] }
            return MainActor.assumeIsolated({
                let size: Size = frame.windowSize
                return [Double(size.width).rounded(.down), Double(size.height).rounded(.down), 0, Double(frame.scroll)]
            })
        })

        functions.define("_documentReferrer", {
            [weak self] () -> String in
            return MainActor.assumeIsolated({ self?.frame?.documentReferrer ?? "" })
        })

        functions.define("_documentTitle", {
            [weak self] () -> String in
            return MainActor.assumeIsolated({ self?.frame?.documentTitle ?? "" })
        })

        functions.define("_setDocumentTitle", {
            [weak self] (title: String) -> Void in
            MainActor.assumeIsolated({ self?.frame?.setDocumentTitle(title) })
        })

        functions.define("_hasFocus", {
            [weak self] () -> Bool in
            return MainActor.assumeIsolated({ self?.frame.map({ $0.tab?.hasFocus($0) ?? false }) ?? false })
        })

        functions.define("_isPageVisible", {
            [weak self] () -> Bool in
            return MainActor.assumeIsolated({ self?.frame?.tab?.isVisible ?? false })
        })
    }

    private func registerNodeEdits(on functions: any ScriptFunctions) {
        functions.define("_createFragment", {
            [weak self] () -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({ self.getHandle(frame.dom.ref(frame.dom.createFragment(DOMFragmentData()))) })
        })

        defineNodeEdit("_checkInsertion", on: functions, { frame, nodes, parent, reference in
            frame.checkInsertion(of: nodes, into: parent, before: reference)
        })
        defineNodeEdit("_insertNodes", on: functions, { frame, nodes, parent, reference in
            frame.insertNodes(nodes, into: parent, before: reference)
        })
        defineNodeEdit("_replaceChildren", on: functions, { frame, nodes, parent, _ in
            frame.replaceChildren(of: parent, with: nodes)
        })

        functions.define("_attachShadow", {
            [weak self] (handle: Int, mode: String) -> Int in
            guard let self, let frame = self.frame, let host: NodeID = self.nodeID(handle),
                let mode: DOMFragmentData.Mode = DOMFragmentData.Mode(rawValue: mode)
            else { return -1 }
            return MainActor.assumeIsolated({ frame.attachShadow(to: host, mode: mode).map({ self.getHandle(frame.dom.ref($0)) }) ?? -1 })
        })
        registerNodeLookup("_shadowRoot", on: functions, { dom, id in dom.shadowRoot(of: id) })
        registerNodeLookup("_templateContents", on: functions, { dom, id in dom.templateContents(of: id) })
        registerNodeLookup("_shadowHost", on: functions, { dom, id in dom.fragment(id)?.host })

        functions.define("_shadowMode", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.dom.fragment(id)?.mode.rawValue ?? "" })
        })

        functions.define("_removeChild", {
            [weak self] (parentHandle: Int, childHandle: Int) -> Int in
            guard let self, let frame = self.frame, let parent: NodeID = self.nodeID(parentHandle), let child: NodeID = self.nodeID(childHandle)
            else { return NodeEditOutcome.notAChild.rawValue }
            return MainActor.assumeIsolated({ frame.removeNode(child, from: parent).rawValue })
        })
    }

    private func defineNodeEdit(
        _ name: String, on functions: any ScriptFunctions,
        _ edit: @escaping @MainActor (Frame, _ nodes: [NodeID], _ parent: NodeID, _ reference: NodeID?) -> NodeEditOutcome
    ) {
        functions.define(name, {
            [weak self] (parentHandle: Int, handles: [Int], referenceHandle: Int) -> Int in
            guard let self, let frame = self.frame, let parent: NodeID = self.nodeID(parentHandle) else { return NodeEditOutcome.wrongPlace.rawValue }
            let nodes: [NodeID] = handles.compactMap({ self.nodeID($0) })
            return MainActor.assumeIsolated({ edit(frame, nodes, parent, self.nodeID(referenceHandle)).rawValue })
        })
    }

    private func registerNodeTraversal(on functions: any ScriptFunctions) {
        registerNodeLookup("_getParent", on: functions, { dom, id in dom.parent(of: id) })
        registerNodeLookup("_firstChild", on: functions, { dom, id in dom.children(of: id).first })
        registerNodeLookup("_previousSibling", on: functions, { dom, id in dom.previousSibling(of: id) })
        registerNodeLookup("_nextSibling", on: functions, { dom, id in dom.nextSibling(of: id) })

        functions.define("_comparePosition", {
            [weak self] (handle: Int, other: Int) -> Int in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle), let other: NodeID = self.nodeID(other) else { return 0x21 }
            return MainActor.assumeIsolated({ frame.dom.position(of: other, from: id) })
        })
        functions.define("_closest", {
            [weak self] (handle: Int, selector: String, climbs: Bool) -> Int in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return -1 }
            return MainActor.assumeIsolated({
                let node: DOMRef = frame.dom.ref(id)
                let chain: [DOMRef] = climbs ? Array(sequence(first: node, next: { $0.parent })) : [node]
                return self.handles(matching: selector, in: chain, scope: id).first ?? -1
            })
        })
        functions.define("_cloneNode", {
            [weak self] (handle: Int, isDeep: Bool) -> Int in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return -1 }
            return MainActor.assumeIsolated({
                guard let copy: NodeID = frame.dom.clone(id, isDeep: isDeep) else { return -1 }
                frame.noteCopiedScripts(in: copy, of: id)
                frame.loadNewImages(in: copy)
                return self.getHandle(frame.dom.ref(copy))
            })
        })
        functions.define("_elementFromPoint", {
            [weak self] (x: Double, y: Double) -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({ frame.element(at: Point(x: x, y: y)).map({ self.getHandle(frame.dom.ref($0)) }) ?? -1 })
        })
        functions.define("_elementsFromPoint", {
            [weak self] (x: Double, y: Double) -> [Int] in
            guard let self, let frame = self.frame else { return [] }
            return MainActor.assumeIsolated({ frame.elements(at: Point(x: x, y: y)).map({ self.getHandle(frame.dom.ref($0)) }) })
        })
        functions.define("_focusedElement", {
            [weak self] () -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({
                guard let focus: NodeID = frame.focus, frame.dom.isConnected(focus) else { return -1 }
                return self.getHandle(frame.dom.ref(focus))
            })
        })

        functions.define("_documentElement", {
            [weak self] () -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated { self.getHandle(frame.nodes) }
        })

        registerRootChild("_documentHead", on: functions, tags: ["head"])
        registerRootChild("_documentBody", on: functions, tags: ["body", "frameset"])

        functions.define("_childNodes", {
            [weak self] (handle: Int) -> [Int] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [] }
            return MainActor.assumeIsolated({
                frame.dom.children(of: id).map({ self.getHandle(frame.dom.ref($0)) })
            })
        })

        functions.define("_nodeType", {
            [weak self] (handle: Int) -> Int in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return 0 }
            return MainActor.assumeIsolated {
                guard let node: DOMNode = frame.dom.node(id) else { return 0 }
                // DOM §4.4: ELEMENT_NODE is 1, TEXT_NODE is 3, COMMENT_NODE is 8, DOCUMENT_NODE is 9,
                // DOCUMENT_TYPE_NODE is 10, DOCUMENT_FRAGMENT_NODE is 11.
                switch node.kind {
                case .element: return 1
                case .text: return 3
                case .comment: return 8
                case .doctype: return 10
                case .fragment(let data): return data.isDocument ? 9 : 11
                }
            }
        })

        functions.define("_tagName", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.dom.tag(of: id) ?? "" })
        })

        functions.define("_nodeKind", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({
                guard let node: DOMNode = frame.dom.node(id) else { return "" }
                switch node.kind {
                case .element(let data): return frame.dom.foreignRoot(around: id).map({ $0 + " " + data.tag }) ?? data.tag
                case .text: return "#text"
                case .comment: return "#comment"
                case .doctype: return "#doctype"
                case .fragment(let data): return data.isDocument ? "#document" : data.host == nil ? "#fragment" : "#shadow"
                }
            })
        })

        functions.define("_getData", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated {
                return frame.dom.text(id)?.text ?? frame.dom.comment(id)?.data ?? ""
            }
        })

        functions.define("_setData", {
            [weak self] (handle: Int, value: String) -> Void in
            MainActor.assumeIsolated({
                guard let self, let frame = self.frame,
                    let id = self.nodeID(handle)
                else { return }
                if frame.dom.isComment(id) {
                    frame.dom.setCommentData(value, of: id)
                    return
                }
                guard frame.dom.isText(id) else { return }
                frame.dom.setText(value, of: id)
                let ref: DOMRef = frame.dom.ref(id)
                LayoutInvalidation.textChanged(ref)
                if let parent: DOMRef = ref.parent {
                    frame.setNeedsStyle(parent)
                }
            })
        })
    }

    private func registerRootChild(_ name: String, on functions: any ScriptFunctions, tags: Set<String>) {
        functions.define(name, {
            [weak self] () -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated {
                let children: [NodeID] = frame.dom.children(of: frame.dom.root)
                guard let found: NodeID = children.first(where: { frame.dom.tag(of: $0).map(tags.contains) ?? false }) else { return -1 }
                return self.getHandle(frame.dom.ref(found))
            }
        })
    }

    private func registerNodeLookup(
        _ name: String,
        on functions: any ScriptFunctions,
        _ lookup: @escaping @MainActor (DOMTree, NodeID) -> NodeID?
    ) {
        functions.define(name, {
            [weak self] (handle: Int) -> Int in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return -1 }
            return MainActor.assumeIsolated {
                guard let found: NodeID = lookup(frame.dom, id) else { return -1 }
                return self.getHandle(frame.dom.ref(found))
            }
        })
    }

    deinit {
        StorageListeners.shared.remove(ObjectIdentifier(self))
        stopIntervals()
        BlobURLStore.shared.removeAll(of: self)
        Task { @MainActor [workers] in workers.removeAbandoned() }
    }

    private func stopIntervals() {
        for timer in intervalTimes.values {
            timer.setEventHandler(handler: nil)
            timer.cancel()
        }
        intervalTimes.removeAll()
    }

    // CSP Level 3 §4.4.1: Saka replaces eval and the function constructors, before any script
    // of the page runs, with ones that throw an EvalError when the policy forbids them.
    func guardStringCompilation() {
        call("guardStringCompilation", for: "guardStringCompilation")
    }

    func defineIDs() {
        call("defineIDs", for: "defineIDs")
    }

    private static func logs(missingAPIs: MissingAPILog?, calls: APICallLog?) -> Set<RuntimeLog> {
        var logs: Set<RuntimeLog> = []
        if RejectionLog.isEnabled { logs.insert(.rejections) }
        if missingAPIs != nil { logs.insert(.missingAPIs) }
        if calls != nil { logs.insert(.calls) }
        return logs
    }

    private func registerLogs(missingAPIs: MissingAPILog?, calls: APICallLog?, on functions: any ScriptFunctions) {
        guard missingAPIs != nil || calls != nil else { return }
        functions.define("_webAPINames", { () -> [String: String] in MissingAPILog.names })
        if let missingAPIs: MissingAPILog { functions.define("_noteMissingAPI", { (name: String) -> Void in missingAPIs.note(name) }) }
        if let calls: APICallLog { functions.define("_noteCall", { (line: String) -> Void in calls.note(line) }) }
    }

    private func open(_ scope: ScriptScope) {
        do {
            try profiler.measure("jsc.runtimeEval", { try engine.openScope(scope) })
        } catch {
            fatalError("the runtime scripts failed to evaluate: \(error)")
        }
    }
}

// MARK: - Requests

extension JSRuntime: ScriptRequestHost {
    var requestSettings: ScriptRequestSettings? {
        return MainActor.assumeIsolated({ frame?.requestSettings(for: currentScript) })
    }

    var resourceTimeline: JSRuntime? { self }

    func performRequestWork(_ work: @escaping @Sendable () -> Void) {
        Task { @MainActor in work() }
    }

    func finishRequest(_ name: String, _ id: Int, _ response: [String: String]) {
        MainActor.assumeIsolated({
            guard let frame, let tab = frame.tab else { return }
            let task: BrowserTask = BrowserTask(name: "finishRequest", priority: .low, measure: tab.browser?.measure) { [weak self] in
                guard let self, frame.js === self else { return }
                self.call(name, [id.scriptValue, response.scriptValue], for: "request")
            }
            tab.taskRunner.scheduleTask(task)
        })
    }
}
