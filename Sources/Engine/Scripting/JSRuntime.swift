import Foundation

class JSRuntime: @unchecked Sendable {
    let engine: any ScriptEngine
    private var intervalTimes: [Int: DispatchSourceTimer] = [:]
    private weak var frame: Frame?
    private(set) var currentScript: NodeID?
    var watchesLayout: Bool = false

    private static let eventDispatchJS: String = "__dispatchInput(__handle, __type)"

    init(frame: Frame, missingAPIs: MissingAPILog? = nil, calls: APICallLog? = nil, navigation: NavigationTiming? = nil) {
        let page: String = MainActor.assumeIsolated({ frame.url?.toString() ?? "" })
        let calls: APICallLog? = calls ?? APICallLog.ifEnabled(page: page)
        let log: MissingAPILog? = (missingAPIs ?? MissingAPILog.ifEnabled(page: page))?.alsoWriting(to: calls)
        self.frame = frame
        self.engine = profiler.measure("jsc.context", {
            MainActor.assumeIsolated({ Self.makeEngine(for: frame, watching: log?.globalWatch) })
        })
        ScriptBasicsBridge(clock: PageClock(startingAt: navigation?.resource.request.start ?? Date())).register(on: engine)
        engine.setGlobal("__navigationRecord", navigation?.scriptValue ?? .undefined)
        profiler.measure("jsc.callbacks", { registerCallbacks() })
        if let calls: APICallLog { prepareCallLog(calls) }
        profiler.measure("jsc.runtime", { loadRuntime() })
        if RejectionLog.isEnabled { logRejections() }
        if let log: MissingAPILog { logMissingAPIs(to: log) }
        if calls != nil { report("call log", { try engine.run("__startCallLog()") }) }
        log?.start()
        MainActor.assumeIsolated({ StorageListeners.shared.add(self) })
    }

    // HTML §8.1.2.2: only frames of one origin can use each other's objects. Saka gives any other
    // frame an engine that cannot hold them.
    @MainActor
    private static func makeEngine(for frame: Frame, watching watch: GlobalWatch?) -> any ScriptEngine {
        let origin: DocumentOrigin = frame.origin
        let related: Frame? = frame.tab?.allFrames.first(where: { (other: Frame) -> Bool in
            other !== frame && other.js != nil && other.origin.isSameOrigin(as: origin)
        })
        return related?.js.engine.makeRelated(watching: watch) ?? PlatformServices.backend.makePageEngine(watching: watch)
    }

    var isAttached: Bool { frame != nil }

    // HTML §7.3.3: a page that is no longer shown runs no more scripts, and what other frames still
    // hold of it must not reach the page that came after it.
    func detach() {
        frame = nil
        stopIntervals()
        MainActor.assumeIsolated({ MessagePortStore.shared.closeAll(of: self) })
        BlobURLStore.shared.removeAll(of: self)
        MainActor.assumeIsolated({ WorkerStore.shared.terminateAll(of: self) })
    }

    @MainActor
    func schedule(_ name: String, _ work: @escaping () -> Void) {
        guard let tab: BrowserTab = frame?.tab else { return }
        tab.taskRunner.scheduleTask(BrowserTask(name: name, priority: .low, measure: tab.browser?.measure, work))
    }

    // HTML §12.2.1 "broadcast": local storage is shared by origin, session storage only inside
    // one tab.
    @MainActor
    func sharesStorage(_ kind: StorageKind, with other: JSRuntime) -> Bool {
        guard let origin: String = LocalStorage.origin(of: frame?.origin.address),
            origin == LocalStorage.origin(of: other.frame?.origin.address)
        else { return false }
        return kind == .local || frame?.tab === other.frame?.tab
    }

    func evaluate<T: ScriptArgument>(_ code: String) -> T? {
        return try? engine.evaluate(code)
    }

    // HTML §4.12.1.1 "execute the script element": currentScript is the script element
    // while it runs, then goes back to its old value, so a script started inside another
    // one (appendChild of a <script src>) hands it back to the outer script.
    func run(script: String, code: String, element: NodeID? = nil, source: String? = nil) {
        let outer: NodeID? = currentScript
        currentScript = element
        defer { currentScript = outer }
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

    func dispatchEvent(type: String, el: DOMRef) -> Bool {
        let handle: Int = getHandle(el)
        engine.setGlobal("__handle", handle.scriptValue)
        engine.setGlobal("__type", type.scriptValue)
        var runsDefault: Bool = false
        report("\(type) event", { runsDefault = try engine.evaluate(Self.eventDispatchJS) })
        return !runsDefault
    }

    func dispatchMouse(_ event: PageMouseEvent, to node: NodeID, isTrusted: Bool = true) -> Bool {
        guard isAttached, let handle: Int = frame.map({ (frame: Frame) -> Int in MainActor.assumeIsolated({ getHandle(frame.dom.ref(node)) }) }) else { return false }
        engine.setGlobal("__mouseMessage", event.scriptValue)
        var runsDefault: Bool = true
        report("\(event.type) event", { runsDefault = try engine.evaluate("__mouse.send(\(handle), __mouseMessage, \(isTrusted))") })
        return !runsDefault
    }

    func crossMouse(from left: NodeID?, to entered: NodeID?, _ event: PageMouseEvent) {
        guard isAttached, let frame else { return }
        let handles: [Int] = MainActor.assumeIsolated({ [left, entered].map({ (node: NodeID?) -> Int in node.map({ getHandle(frame.dom.ref($0)) }) ?? -1 }) })
        engine.setGlobal("__mouseMessage", event.scriptValue)
        report("mouse event", { try engine.run("__mouse.cross(\(handles[0]), \(handles[1]), __mouseMessage)") })
    }

    func dispatchChange(of element: DOMRef) {
        report("change event", { try engine.run("__dispatchChange(\(getHandle(element)))") })
    }

    func dispatchSubmit(_ form: DOMRef, submitter: DOMRef?) -> Bool {
        let handles: (form: Int, submitter: Int) = (getHandle(form), submitter.map({ getHandle($0) }) ?? -1)
        var runsDefault: Bool = false
        report("submit event", { runsDefault = try engine.evaluate("__dispatchSubmit(\(handles.form), \(handles.submitter))") })
        return !runsDefault
    }

    func updateMediaQueries() {
        report("media queries", { try engine.run("__mediaLists.update()") })
    }

    func updateResizeObservers() {
        report("ResizeObserver", { try engine.run("__resizeObservers.update()") })
    }

    func updateIntersectionObservers() {
        report("IntersectionObserver", { try engine.run("__intersectionObservers.update()") })
    }

    @MainActor
    func dispatchPopState() {
        report("popstate event", { try engine.run("__historyMoved()") })
    }

    @MainActor
    func dispatchHashChange(from old: WebURL, to new: WebURL) {
        schedule("hashchange", { [weak self] in
            guard let self, isAttached else { return }
            engine.setGlobal("__addresses", .object(["oldURL": .string(old.toString()), "newURL": .string(new.toString())]))
            report("hashchange event", { try self.engine.run("__fire(window, new HashChangeEvent('hashchange', __addresses))") })
        })
    }

    func submittedEntries(of form: DOMRef, submitter: DOMRef?) -> String {
        var entries: String = ""
        report("formdata event", { entries = try engine.evaluate("__submittedEntries(\(getHandle(form)), \(submitter.map({ getHandle($0) }) ?? -1))") })
        return entries
    }

    func stylesheetText(of element: DOMRef) -> String? {
        var text: String? = ""
        report("stylesheet", { text = try engine.evaluate("__sheetText(\(getHandle(element)))") })
        return text
    }

    func dispatchVisibilityChange() {
        report("visibilitychange event", { try engine.run("__dispatchVisibilityChange()") })
    }

    func dispatchMessage(_ message: WindowMessage) {
        engine.setGlobal("__message", message.scriptValue)
        report("message event", { try engine.run("__dispatchMessage(__message)") })
    }

    func dispatchPortMessage(_ message: PortMessage, to id: Int) {
        engine.setGlobal("__message", .object(["data": message.data.scriptValue, "ports": message.ports.scriptValue]))
        report("message event", { try engine.run("__dispatchPortMessage(\(id), __message)") })
    }

    func dispatchWorker(_ event: String, _ value: ScriptValue, to id: Int) {
        engine.setGlobal("__message", value)
        report("worker \(event)", { try engine.run("__workers.\(event)(\(id), __message)") })
    }

    func addResource(_ timing: ResourceTiming) {
        guard isAttached else { return }
        engine.setGlobal("__resourceRecord", timing.scriptValue)
        report("resource timing", { try engine.run("__resourceBuffer.add(__resourceRecord)") })
    }

    func openBlankDocument() {
        report("about:blank", { try engine.run("__openBlankDocument()") })
    }

    func rememberFrames() {
        report("rememberFrames", { try engine.run("__windows.rememberPages()") })
    }

    func defineFrames() {
        report("defineFrames", { try engine.run("__defineFrames()") })
    }

    func dispatchStorage(_ change: StorageChange, _ kind: StorageKind) {
        engine.setGlobal("__storageChange", change.scriptValue)
        engine.setGlobal("__storageKind", kind.rawValue.scriptValue)
        report("storage event", { try engine.run("__dispatchStorage(__storageChange, __storageKind)") })
    }

    func dispatchLoad(_ element: DOMRef) {
        dispatchResourceEvent("load", element)
    }

    func dispatchError(_ element: DOMRef) {
        dispatchResourceEvent("error", element)
    }

    private func dispatchResourceEvent(_ type: String, _ element: DOMRef) {
        engine.setGlobal("__handle", getHandle(element).scriptValue)
        engine.setGlobal("__type", type.scriptValue)
        report("\(type) event", { try engine.run("__dispatchResourceEvent(__handle, __type)") })
    }

    func finishParsing() {
        report("DOMContentLoaded event", { try engine.run("__finishParsing()") })
    }

    func finishLoading() {
        report("load event", { try engine.run("__finishLoading()") })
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
            let reachable: [Int] = try engine.evaluate("__nodes.sweep()")
            MainActor.assumeIsolated({ frame?.releaseRemovedNodes(keeping: reachable.compactMap({ nodeID($0) })) })
        })
    }

    private func registerNodeStore() {
        engine.define("_treeRoots", {
            [weak self] (handles: [Int]) -> [Int] in
            guard let self, let frame = self.frame else { return [] }
            return MainActor.assumeIsolated({
                handles.map({ (handle: Int) -> Int in
                    guard let id: NodeID = self.nodeID(handle) else { return -1 }
                    return Int(frame.dom.treeRoot(of: id).raw)
                })
            })
        })

        engine.define("_scheduleNodeSweep", {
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
        guard let dom: DOMTree = nodes.first?.dom else { return [] }
        let list: [any CSSSelector] = (try? CSSParser(selectorText).selectorList()) ?? []
        var snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: dom)
        let pageRoot: Int = snapshot.root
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
        let parsed: DOMTree = HTMLParser(body: "<html><body>\(markup)</body></html>", isScripting: dom.ownerDocument(of: context ?? id) == nil).parse()
        let body: NodeID? = parsed.children(of: parsed.root).first(where: { parsed.tag(of: $0) == "body" })
        dom.setChildren([], of: id)
        for child in body.map({ parsed.children(of: $0) }) ?? [] {
            dom.cloneSubtree(parsed, child, into: id)
        }
    }

    private func registerCallbacks() {
        registerNodeStore()

        engine.define("_reportException", {
            (script: String, message: String, stack: String?) -> Void in
            print(ScriptErrorReport(script: script, error: ScriptError(message: message, stack: stack)).text)
        })

        engine.define("_querySelectorAll", {
            [weak self] (selectorText: String) -> [Int] in
            guard let self, let frame = self.frame else { return [] }
            return MainActor.assumeIsolated({ self.handles(matching: selectorText, in: treeToList(frame.nodes), scope: frame.dom.root) })
        })

        engine.define("_querySelectorAllInside", {
            [weak self] (handle: Int, selectorText: String) -> [Int] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [] }
            return MainActor.assumeIsolated({
                self.handles(matching: selectorText, in: treeToList(frame.dom.ref(id)).dropFirst(), scope: id)
            })
        })

        engine.define("_documentElementsByTagName", {
            [weak self] (name: String) -> [Int] in
            guard let self, let frame = self.frame else { return [] }
            return MainActor.assumeIsolated({
                let root: NodeID = frame.dom.root
                let matchesRoot: Bool = name == "*" || frame.dom.tag(of: root) == name.lowercased()
                let found: [NodeID] = (matchesRoot ? [root] : []) + frame.dom.descendants(of: root, tag: name)
                return found.map({ self.getHandle(frame.dom.ref($0)) })
            })
        })

        engine.define("_getElementsByTagName", {
            [weak self] (handle: Int, name: String) -> [Int] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [] }
            return MainActor.assumeIsolated({
                frame.dom.descendants(of: id, tag: name).map({ self.getHandle(frame.dom.ref($0)) })
            })
        })

        engine.define("_getNonce", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated({ frame.dom.nonce(of: id) })
        })

        engine.define("_setNonce", {
            [weak self] (handle: Int, value: String) -> Void in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return }
            MainActor.assumeIsolated({ frame.dom.setNonce(value, of: id) })
        })

        engine.define("_elementByID", {
            [weak self] (wanted: String) -> Int in
            guard let self, let frame = self.frame, !wanted.isEmpty else { return -1 }
            return MainActor.assumeIsolated({
                let found: DOMRef? = treeToList(frame.nodes).first(where: { $0.element?.attributes["id"] == wanted })
                return found.map({ self.getHandle($0) }) ?? -1
            })
        })

        engine.define("_elementByIDInside", {
            [weak self] (handle: Int, wanted: String) -> Int in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle), !wanted.isEmpty else { return -1 }
            return MainActor.assumeIsolated({
                let found: DOMRef? = treeToList(frame.dom.ref(id)).dropFirst().first(where: { $0.element?.attributes["id"] == wanted })
                return found.map({ self.getHandle($0) }) ?? -1
            })
        })

        engine.define("_getIDs", {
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

        engine.define("_getAttribute", {
            [weak self] (handle: Int, attr: String) -> String? in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return nil }
            return MainActor.assumeIsolated({ frame.dom.attribute(attr, of: id) })
        })

        engine.define("_hasAttribute", {
            [weak self] (handle: Int, attr: String) -> Bool in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return false }
            return MainActor.assumeIsolated { frame.dom.attribute(attr, of: id) != nil }
        })

        engine.define("_setAttribute", {
            [weak self] (handle: Int, attr: String, value: String) -> Void in
            MainActor.assumeIsolated({
                guard let self, let frame = self.frame,
                    let id = self.nodeID(handle),
                    frame.dom.isElement(id)
                else { return }
                let gainsSource: Bool = attr == "src" && frame.dom.attribute(attr, of: id) == nil
                frame.dom.setAttribute(attr, value, of: id)
                frame.attributeChanged(attr, of: id)
                Self.attributeChanged(attr, of: id, in: frame)
                // HTML §4.12.1: a connected script also starts when it gets a src it did not have.
                if gainsSource, frame.dom.tag(of: id) == "script" {
                    frame.runNewScripts(in: frame.dom.ref(id))
                }
            })
        })

        engine.define("_removeAttribute", {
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

        engine.define("_attributes", {
            [weak self] (handle: Int) -> [String: String] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [:] }
            return MainActor.assumeIsolated({ frame.dom.attributes(of: id) ?? [:] })
        })

        engine.define("_getCookie", {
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

        engine.define("_setCookie", {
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

        engine.define("_currentScript", {
            [weak self] () -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated {
                guard let id: NodeID = self.currentScript, frame.dom.shadowRoot(around: id) == nil else { return -1 }
                return self.getHandle(frame.dom.ref(id))
            }
        })

        registerNodeTraversal()

        engine.define("_serializeInner", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated({
                return HTMLSerializer.inner(of: frame.dom.ref(id))
            })
        })

        engine.define("_serializeOuter", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated({ HTMLSerializer.markup(of: frame.dom.ref(id)) })
        })

        engine.define("_getTextContent", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated({ self.textContent(of: frame.dom.ref(id)) })
        })

        engine.define("_setTextContent", {
            [weak self] (handle: Int, value: String) -> Void in
            MainActor.assumeIsolated({
                guard let self, let frame = self.frame,
                    let id = self.nodeID(handle), frame.dom.canHaveChildren(id)
                else { return }
                _ = frame.replaceChildren(of: id, with: value.isEmpty ? [] : [frame.dom.createText(value)])
            })
        })

        engine.define("_innerHTML", {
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

        engine.define("_parseMarkup", {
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

        engine.define("_treeRevision", {
            [weak self] () -> Int in
            return MainActor.assumeIsolated({ self?.frame.map({ Int($0.dom.treeRevision) }) ?? -1 })
        })

        engine.define("_domRevision", {
            [weak self] () -> Int in
            return MainActor.assumeIsolated({ self?.frame.map({ Int($0.dom.revision) }) ?? -1 })
        })

        engine.define("_children", {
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

        engine.define("_createElement", {
            [weak self] (tag: String) -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated {
                // DOM §4.5 "createElement": an HTML document stores the name in lowercase.
                let id: NodeID = frame.dom.createElement(tag: tag.lowercased(), attributes: [:])
                return self.getHandle(frame.dom.ref(id))
            }
        })

        engine.define("_createText", {
            [weak self] (data: String) -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({ self.getHandle(frame.dom.ref(frame.dom.createText(data))) })
        })

        engine.define("_createComment", {
            [weak self] (data: String) -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({ self.getHandle(frame.dom.ref(frame.dom.createComment(data))) })
        })

        registerNodeEdits()
        registerGeometry()
        registerImages()
        MediaQueryBridge(frame: { [weak self] in self?.frame }).register(on: engine)

        engine.define("_requestAnimationFrame", {
            [weak self] () -> Void in
            guard let frame = self?.frame else { return }
            MainActor.assumeIsolated({
                guard let tab = frame.tab, tab.browser?.activeTab === tab else { return }
                tab.browser?.setNeedsAnimationFrame(tab)
            })
        })

        engine.define("__allowsEventHandler", {
            [weak self] (handle: Int, code: String) -> Bool in
            guard let self, let frame = self.frame, let id = self.nodeID(handle) else { return false }
            return MainActor.assumeIsolated({ frame.allowsInline(code, as: .eventHandler, by: id) })
        })

        engine.define("__allowsStringCompilation", {
            [weak self] () -> Bool in
            guard let self, let frame = self.frame else { return false }
            return MainActor.assumeIsolated({ frame.allowsStringCompilation(by: self.currentScript) })
        })

        engine.define("_allowsTrustedTypePolicy", {
            [weak self] (name: String, isTaken: Bool) -> Bool in
            guard let self, let frame = self.frame else { return false }
            return MainActor.assumeIsolated({ frame.allowsTrustedTypePolicy(name, isTaken: isTaken, by: self.currentScript) })
        })

        engine.define("__runTimerCode", {
            [weak self] (code: String) -> Void in
            guard let self else { return }
            let source: String? = MainActor.assumeIsolated({ self.frame?.url?.toString() })
            self.run(script: "timer string", code: code, source: source)
        })

        engine.define("__setTimeout", {
            [weak self] (handle: Int, time: Double) -> Void in
            let delay: Double = time / 1000.0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                Task { @MainActor in
                    guard let self, let frame = self.frame, let tab = frame.tab else { return }
                    let task: BrowserTask = BrowserTask(
                        name: "runSetTimeout", priority: .low, measure: tab.browser?.measure
                    ) {
                        guard frame.js === self else { return }
                        self.run(script: "setTimeout", code: "__runSetTimeout(\(handle))")
                    }
                    tab.taskRunner.scheduleTask(task)
                }
            }
        })

        engine.define("__setInterval", {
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
                        self.run(script: "setInterval", code: "__runSetInterval(\(handle))")
                    }
                    tab.taskRunner.scheduleTask(task)
                }
            })
            timer.resume()
            self.intervalTimes[handle] = timer
        })

        engine.define("__clearInterval", {
            [weak self] (handle: Int) -> Void in
            guard let self else { return }
            if let timer = self.intervalTimes[handle] {
                timer.setEventHandler(handler: nil)
                timer.cancel()
                self.intervalTimes.removeValue(forKey: handle)
            }
        })

        engine.define("_setScrollTop", {
            [weak self] (handle: Int, value: Double) -> Void in
            MainActor.assumeIsolated({
                guard let self, let id = self.nodeID(handle),
                    let frame = self.frame, frame.dom.isElement(id)
                else { return }
                frame.dom.side.scrollOffsets[id] = CGFloat(value)
                frame.setNeedsPaint()
            })
        })

        engine.define("_focusElement", {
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

        registerStyles()
        registerStylesheets()
        registerMouse()
        registerForms()

        engine.define("_getLocationHref", {
            [weak self] () -> String in
            MainActor.assumeIsolated({ self?.frame?.url?.toString() ?? "" })
        })

        engine.define("_baseURL", {
            [weak self] () -> String in
            MainActor.assumeIsolated({ self?.frame?.baseURL?.toString() ?? "" })
        })

        engine.define("_setLocationHref", {
            [weak self] (raw: String) -> Void in
            MainActor.assumeIsolated({ self?.frame?.navigateToLocation(raw) })
        })

        engine.define("_reload", {
            [weak self] () -> Void in
            MainActor.assumeIsolated({
                guard let frame = self?.frame else { return }
                frame.tab?.reload(frame)
            })
        })

        HistoryBridge(frame: { [weak self] in self?.frame }).register(on: engine)
        DocumentBridge(frame: { [weak self] in self?.frame }, node: { [weak self] in self?.nodeID($0) }).register(on: engine)
        LayoutObserverBridge(frame: { [weak self] in self?.frame }, node: { [weak self] in self?.nodeID($0) }).register(on: engine)

        WindowBridge(
            frame: { [weak self] in self?.frame },
            element: { [weak self] handle in
                guard let self, let frame = self.frame, let id = self.nodeID(handle) else { return nil }
                return frame.dom.ref(id).element
            }
        ).register(on: engine)

        MessagePortBridge(owner: { [weak self] in self.flatMap({ $0.isAttached ? $0 : nil }) }).register(on: engine)

        BlobURLBridge(page: { [weak self] in
            guard let self, let frame = self.frame else { return nil }
            return (self, MainActor.assumeIsolated({ frame.origin }))
        }).register(on: engine)

        WorkerBridge(page: { [weak self] in
            guard let self, let frame = self.frame else { return nil }
            return (self, frame)
        }).register(on: engine)

        StorageBridge(
            engine: engine,
            frame: { [weak self] in self?.frame },
            announce: { [weak self] change, kind in
                guard let self else { return }
                StorageListeners.shared.broadcast(change, kind, from: self)
            }
        ).register()

        ScriptRequestBridge(host: self).register(on: engine)
        CryptoBridge(host: { [weak self] in self }, isSecure: { [weak self] () -> Bool in
            MainActor.assumeIsolated({ self?.frame?.isSecureContext ?? false })
        }).register(on: engine)

        CanvasBridge(
            engine: engine,
            elementForHandle: { [weak self] handle in
                guard let self, let frame = self.frame,
                    let id = self.nodeID(handle)
                else { return nil }
                return frame.dom.ref(id).element
            },
            requestPaint: { [weak self] in self?.frame?.setNeedsPaint() },
            displayScale: { [weak self] in self?.frame?.tab?.browser?.display.scale ?? 1 }
        ).register()
    }

    private func registerForms() {
        engine.define("_submitForm", {
            [weak self] (handle: Int) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({ frame.dom.ref(id).element.map({ frame.submit($0, by: nil) }) })
        })
        engine.define("_formEntries", {
            [weak self] (handle: Int, submitter: Int) -> FormEntries in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return FormEntries() }
            return MainActor.assumeIsolated({ frame.dom.ref(id).element.map({ FormEntries(form: $0, submitter: self.nodeID(submitter)) }) ?? FormEntries() })
        })
        engine.define("_requestSubmit", {
            [weak self] (handle: Int, submitter: Int) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({
                guard frame.dom.isConnected(id), let form: ElementRef = frame.dom.ref(id).element else { return }
                frame.requestSubmit(form, by: self.nodeID(submitter).flatMap({ frame.dom.ref($0).element }))
            })
        })
        engine.define("_supportsDeclaration", { (name: String, value: String) -> Bool in DeclarationSupport.supports(name, value) })
        engine.define("_supportsCondition", { (text: String) -> Bool in SupportsCondition.evaluate(text) ?? false })
        engine.define("_attributeNameText", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.dom.element(id)?.list.names.joined(separator: "\n") ?? "" })
        })
    }

    private func registerStyles() {
        engine.define("_styleNames", {
            () -> String in
            return (StyleText.longhands + StyleText.shorthands + StyleText.writeOnly).joined(separator: " ")
        })
        engine.define("_computedStyleNames", { () -> String in StyleText.longhands.joined(separator: " ") })
        engine.define("_computedStyle", {
            [weak self] (handle: Int, name: String) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.resolvedStyle(name, of: id) })
        })

        engine.define("_styleValue", { (text: String, name: String) -> String in InlineStyle(text).value(name) })
        engine.define("_isStyleImportant", { (text: String, name: String) -> Bool in InlineStyle(text).isImportant(name) })
        engine.define("_styleNamesIn", { (text: String) -> String in InlineStyle(text).names.joined(separator: " ") })
        engine.define("_styleText", { (text: String) -> String in InlineStyle(text).text })
        engine.define("_styleWith", {
            (text: String, name: String, value: String, isImportant: Bool) -> String in
            var style: InlineStyle = InlineStyle(text)
            style.set(name, value, isImportant: isImportant)
            return style.text
        })
        engine.define("_setInlineStyle", {
            [weak self] (handle: Int, name: String, value: String, isImportant: Bool) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({
                frame.changeInlineStyle(of: id, { (style: inout InlineStyle) in style.set(name, value, isImportant: isImportant) })
            })
        })
    }

    private func registerStylesheets() {
        engine.define("_stylesheetVersion", {
            [weak self] () -> String in
            return MainActor.assumeIsolated({ self?.frame?.stylesheetVersion ?? "" })
        })
        engine.define("_stylesheetSource", {
            [weak self] (handle: Int) -> String? in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return nil }
            return MainActor.assumeIsolated({ frame.scriptStylesheet(of: id)?.source })
        })
        engine.define("_isStylesheetReadable", {
            [weak self] (handle: Int) -> Bool in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return false }
            return MainActor.assumeIsolated({ frame.scriptStylesheet(of: id)?.isReadable ?? false })
        })
        engine.define("_noteSheetEdit", {
            [weak self] (handle: Int) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({ frame.stylesheetEdited(id) })
        })
    }

    private func registerMouse() {
        engine.define("_clickElement", {
            [weak self] (handle: Int) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({ frame.clickFromScript(id) })
        })
        engine.define("_isChecked", {
            [weak self] (handle: Int) -> Bool in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return false }
            return MainActor.assumeIsolated({ frame.dom.isChecked(id) })
        })
        engine.define("_setChecked", {
            [weak self] (handle: Int, isChecked: Bool) -> Void in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return }
            MainActor.assumeIsolated({
                guard let element: ElementRef = frame.dom.ref(id).element else { return }
                frame.setChecked(isChecked, of: element)
            })
        })
        engine.define("_boxSizes", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [0, 0, 0, 0, 0, 0] }
            return MainActor.assumeIsolated({ frame.boxSizes(of: id).map({ Double($0).rounded() }) })
        })
        engine.define("_devicePixelRatio", {
            [weak self] () -> Double in
            return MainActor.assumeIsolated({ self?.frame?.devicePixelRatio ?? 1 })
        })
        engine.define("_screenSizes", {
            [weak self] () -> [Double] in
            return MainActor.assumeIsolated({ (self?.frame?.screenSizes ?? [0, 0, 0, 0]).map({ Double($0).rounded() }) })
        })
    }

    private func registerImages() {
        // HTML §4.8.3: whether the image is complete, and its natural size.
        engine.define("_imageState", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [0, 0, 0] }
            return MainActor.assumeIsolated({ frame.imageState(of: id) })
        })
        engine.define("_imageAddress", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.state.document.resources.images.requests.pairs[id]?.current.url?.toString() ?? "" })
        })
        engine.define("_imageBox", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [] }
            return MainActor.assumeIsolated({ frame.contentSize(of: id).map({ [Double($0.width).rounded(), Double($0.height).rounded()] }) ?? [] })
        })
        engine.define("_loadingImages", {
            [weak self] () -> [Int] in
            return MainActor.assumeIsolated({ self?.frame?.state.document.resources.images.requests.loading.map({ Int($0.raw) }) ?? [] })
        })
    }

    private func registerGeometry() {
        engine.define("_boundingRect", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [0, 0, 0, 0] }
            return MainActor.assumeIsolated({
                guard let rect: Rect = frame.boundingRect(of: id) else { return [0, 0, 0, 0] }
                return [Double(rect.left), Double(rect.top), Double(rect.right - rect.left), Double(rect.bottom - rect.top)]
            })
        })

        engine.define("_clientRects", {
            [weak self] (handle: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return [] }
            return MainActor.assumeIsolated({
                frame.clientRects(of: id).flatMap({ [Double($0.left), Double($0.top), Double($0.right - $0.left), Double($0.bottom - $0.top)] })
            })
        })

        engine.define("_textRects", {
            [weak self] (handle: Int, start: Int, end: Int) -> [Double] in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle), start <= end else { return [] }
            return MainActor.assumeIsolated({
                frame.textRects(of: id, in: start..<end).flatMap({ [Double($0.left), Double($0.top), Double($0.right - $0.left), Double($0.bottom - $0.top)] })
            })
        })

        engine.define("_windowGeometry", {
            [weak self] () -> [Double] in
            guard let self, let frame = self.frame else { return [0, 0, 0, 0] }
            return MainActor.assumeIsolated({
                let size: Size = frame.windowSize
                return [Double(size.width).rounded(.down), Double(size.height).rounded(.down), 0, Double(frame.scroll)]
            })
        })

        engine.define("_documentReferrer", {
            [weak self] () -> String in
            return MainActor.assumeIsolated({ self?.frame?.documentReferrer ?? "" })
        })

        engine.define("_documentTitle", {
            [weak self] () -> String in
            return MainActor.assumeIsolated({ self?.frame?.documentTitle ?? "" })
        })

        engine.define("_setDocumentTitle", {
            [weak self] (title: String) -> Void in
            MainActor.assumeIsolated({ self?.frame?.setDocumentTitle(title) })
        })

        engine.define("_isPageVisible", {
            [weak self] () -> Bool in
            return MainActor.assumeIsolated({ self?.frame?.tab?.isVisible ?? false })
        })
    }

    private func registerNodeEdits() {
        engine.define("_createFragment", {
            [weak self] () -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({ self.getHandle(frame.dom.ref(frame.dom.createFragment(DOMFragmentData()))) })
        })

        defineNodeEdit("_checkInsertion", { frame, nodes, parent, reference in
            frame.checkInsertion(of: nodes, into: parent, before: reference)
        })
        defineNodeEdit("_insertNodes", { frame, nodes, parent, reference in
            frame.insertNodes(nodes, into: parent, before: reference)
        })
        defineNodeEdit("_replaceChildren", { frame, nodes, parent, _ in
            frame.replaceChildren(of: parent, with: nodes)
        })

        engine.define("_attachShadow", {
            [weak self] (handle: Int, mode: String) -> Int in
            guard let self, let frame = self.frame, let host: NodeID = self.nodeID(handle),
                let mode: DOMFragmentData.Mode = DOMFragmentData.Mode(rawValue: mode)
            else { return -1 }
            return MainActor.assumeIsolated({ frame.attachShadow(to: host, mode: mode).map({ self.getHandle(frame.dom.ref($0)) }) ?? -1 })
        })
        registerNodeLookup("_shadowRoot", { dom, id in dom.shadowRoot(of: id) })
        registerNodeLookup("_shadowHost", { dom, id in dom.fragment(id)?.host })

        engine.define("_shadowMode", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.dom.fragment(id)?.mode.rawValue ?? "" })
        })

        engine.define("_removeChild", {
            [weak self] (parentHandle: Int, childHandle: Int) -> Int in
            guard let self, let frame = self.frame, let parent: NodeID = self.nodeID(parentHandle), let child: NodeID = self.nodeID(childHandle)
            else { return NodeEditOutcome.notAChild.rawValue }
            return MainActor.assumeIsolated({ frame.removeNode(child, from: parent).rawValue })
        })
    }

    private func defineNodeEdit(
        _ name: String, _ edit: @escaping @MainActor (Frame, _ nodes: [NodeID], _ parent: NodeID, _ reference: NodeID?) -> NodeEditOutcome
    ) {
        engine.define(name, {
            [weak self] (parentHandle: Int, handles: [Int], referenceHandle: Int) -> Int in
            guard let self, let frame = self.frame, let parent: NodeID = self.nodeID(parentHandle) else { return NodeEditOutcome.wrongPlace.rawValue }
            let nodes: [NodeID] = handles.compactMap({ self.nodeID($0) })
            return MainActor.assumeIsolated({ edit(frame, nodes, parent, self.nodeID(referenceHandle)).rawValue })
        })
    }

    private func registerNodeTraversal() {
        registerNodeLookup("_getParent", { dom, id in dom.parent(of: id) })
        registerNodeLookup("_firstChild", { dom, id in dom.children(of: id).first })
        registerNodeLookup("_previousSibling", { dom, id in dom.previousSibling(of: id) })
        registerNodeLookup("_nextSibling", { dom, id in dom.nextSibling(of: id) })

        engine.define("_comparePosition", {
            [weak self] (handle: Int, other: Int) -> Int in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle), let other: NodeID = self.nodeID(other) else { return 0x21 }
            return MainActor.assumeIsolated({ frame.dom.position(of: other, from: id) })
        })
        engine.define("_closest", {
            [weak self] (handle: Int, selector: String, climbs: Bool) -> Int in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return -1 }
            return MainActor.assumeIsolated({
                let node: DOMRef = frame.dom.ref(id)
                let chain: [DOMRef] = climbs ? Array(sequence(first: node, next: { $0.parent })) : [node]
                return self.handles(matching: selector, in: chain, scope: id).first ?? -1
            })
        })
        engine.define("_cloneNode", {
            [weak self] (handle: Int, isDeep: Bool) -> Int in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return -1 }
            return MainActor.assumeIsolated({
                guard let copy: NodeID = frame.dom.clone(id, isDeep: isDeep) else { return -1 }
                frame.loadNewImages(in: copy)
                return self.getHandle(frame.dom.ref(copy))
            })
        })
        engine.define("_elementFromPoint", {
            [weak self] (x: Double, y: Double) -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({ frame.element(at: Point(x: x, y: y)).map({ self.getHandle(frame.dom.ref($0)) }) ?? -1 })
        })
        engine.define("_focusedElement", {
            [weak self] () -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated({
                guard let focus: NodeID = frame.focus, frame.dom.isConnected(focus) else { return -1 }
                return self.getHandle(frame.dom.ref(focus))
            })
        })

        engine.define("_documentElement", {
            [weak self] () -> Int in
            guard let self, let frame = self.frame else { return -1 }
            return MainActor.assumeIsolated { self.getHandle(frame.nodes) }
        })

        registerRootChild("_documentHead", tags: ["head"])
        registerRootChild("_documentBody", tags: ["body", "frameset"])

        engine.define("_childNodes", {
            [weak self] (handle: Int) -> [Int] in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return [] }
            return MainActor.assumeIsolated({
                frame.dom.children(of: id).map({ self.getHandle(frame.dom.ref($0)) })
            })
        })

        engine.define("_nodeType", {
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

        engine.define("_tagName", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame, let id: NodeID = self.nodeID(handle) else { return "" }
            return MainActor.assumeIsolated({ frame.dom.tag(of: id) ?? "" })
        })

        engine.define("_nodeKind", {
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

        engine.define("_getData", {
            [weak self] (handle: Int) -> String in
            guard let self, let frame = self.frame,
                let id = self.nodeID(handle)
            else { return "" }
            return MainActor.assumeIsolated {
                return frame.dom.text(id)?.text ?? frame.dom.comment(id)?.data ?? ""
            }
        })

        engine.define("_setData", {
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

    private func registerRootChild(_ name: String, tags: Set<String>) {
        engine.define(name, {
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
        _ lookup: @escaping @MainActor (DOMTree, NodeID) -> NodeID?
    ) {
        engine.define(name, {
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
        stopIntervals()
        BlobURLStore.shared.removeAll(of: self)
        Task { @MainActor in WorkerStore.shared.removeAbandoned() }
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
        report("guardStringCompilation", { try engine.run("__guardStringCompilation()") })
    }

    func defineIDs() {
        report("defineIDs", { try engine.run("__defineIDs()") })
    }

    func logRejections() {
        runResource("rejection-log")
    }

    private func logMissingAPIs(to log: MissingAPILog) {
        defineAPINames()
        engine.define("_noteMissingAPI", { (name: String) -> Void in log.note(name) })
        runResource("missing-api-log")
    }

    private func defineAPINames() {
        engine.define("_webAPINames", { () -> [String: String] in MissingAPILog.names })
    }

    private func prepareCallLog(_ log: APICallLog) {
        defineAPINames()
        engine.define("_noteCall", { (line: String) -> Void in log.note(line) })
        runResource("api-call-log")
    }

    private func loadRuntime() {
        for name: String in RuntimeScripts.shared + RuntimeScripts.page { runResource(name) }
    }

    private func runResource(_ name: String) {
        let source: String = profiler.measure("jsc.runtimeHead", { RuntimeScripts.source(of: name) })
        do {
            try profiler.measure("jsc.runtimeEval", { try engine.run(source) })
        } catch {
            fatalError("\(name).js failed to evaluate: \(error)")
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

    func finishRequest(_ callback: String, _ id: Int, _ response: [String: String]) {
        MainActor.assumeIsolated({
            guard let frame, let tab = frame.tab else { return }
            let task: BrowserTask = BrowserTask(name: "finishRequest", priority: .low, measure: tab.browser?.measure) { [weak self] in
                guard let self, frame.js === self else { return }
                self.engine.setGlobal("__response", response.scriptValue)
                self.report("request", { try self.engine.run("\(callback)(\(id), __response)") })
            }
            tab.taskRunner.scheduleTask(task)
        })
    }
}
