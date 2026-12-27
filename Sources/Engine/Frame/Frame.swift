import Foundation

typealias ResourceLoad = (index: Int, url: WebURL, ref: WebURL?)

struct ResourceLoads {
    let styleURLs: [ResourceLoad]
    let scriptURLs: [ResourceLoad]
    let imageURLs: [ResourceLoad]
}

@MainActor
class Frame {
    static let scrollStep: CGFloat = 100

    let links: FrameLinks

    var state: FrameState
    private var styleSnapshotCache: StyleSnapshot?
    private var transformedNodes: Set<NodeID> = []
    private var layoutInFlight: Bool = false
    private var layoutInFlightDirty: Bool = false
    private var layoutJobMovesViewportOnly: Bool = false
    private var layoutJobID: UInt = 0
    private var layoutJobKey: LayoutJobKey?
    private var viewportGeometryPending: Bool = false
    private var hoversText: Bool = false
    private var layoutSize: Size = .zero
    private(set) var paintedLayoutSize: Size = .zero
    private(set) var textSelection: TextSelection?

    var tab: BrowserTab? { links.tab }
    var parentFrame: Frame? { tab?.frame(links.parent) }
    var frameElement: NodeID? { links.element }
    var windowID: Int { links.id.raw }

    var url: WebURL! { state.document.meta.url }
    var dom: DOMTree { state.document.dom }
    var nodes: DOMRef { DOMRef(id: dom.root, dom: dom) }

    func setURL(_ newURL: WebURL) {
        state.document.meta.url = newURL
    }

    func replaceDOM(_ newDOM: DOMTree) {
        guard dom !== newDOM else { return }
        newDOM.links.tab = tab
        newDOM.scheduleNextRelease()
        state.document.dom = newDOM
        styleSnapshotCache = nil
        transformedNodes = []
        state.layout.tree.box = nil
        state.layout.tree.isDirty = true
        state.layout.targets.clear()
        state.runtime.interaction.scrollFocus = nil
        textSelection = nil
        state.display.composite.updates.removeAll()
        state.runtime.schedule.needsRender = true
        state.display.paint.isNeeded = true
    }

    func setStyleRules(_ newRules: [RuleIndex.Rule]) {
        state.document.sheets.rules = newRules
        state.document.sheets.index.shadows.trees = [:]
        state.document.sheets.index.list.rulesRevision += 1
        state.document.sheets.pending.needsHasPrecompute = true
    }

    func appendStyleRules(_ newRules: [RuleIndex.Rule]) {
        state.document.sheets.rules.append(contentsOf: newRules)
        state.document.sheets.index.list.rulesRevision += 1
        state.document.sheets.pending.needsHasPrecompute = true
    }

    private var allStyleRules: [RuleIndex.Rule] {
        let rules: [RuleIndex.Rule] = state.document.sheets.index.list.sorted
        return state.document.sheets.index.shadows.trees.isEmpty ? rules : rules + state.document.sheets.index.shadows.rules
    }

    private var treeRules: TreeRules {
        let index: RuleIndexState = state.document.sheets.index
        return TreeRules(document: index.list.index, userAgent: index.shadows.userAgent, shadows: index.shadows.trees.mapValues({ $0.index }))
    }

    // CSS Shadow 1 §4.2: a name is looked for in its own tree first, and then in the trees around it.
    private func keyframes(_ name: String, for node: NodeID) -> [Keyframe]? {
        var tree: NodeID? = dom.shadowRoot(of: node) ?? dom.shadowRoot(around: node)
        while let root: NodeID = tree {
            if let found: [Keyframe] = state.document.sheets.index.shadows.trees[root]?.keyframes[name] { return found }
            tree = dom.fragment(root)?.host.flatMap({ dom.shadowRoot(around: $0) })
        }
        return state.document.sheets.keyframes[name]
    }

    func attachShadow(to host: NodeID, mode: DOMFragmentData.Mode) -> NodeID? {
        guard let root: NodeID = dom.attachShadow(to: host, mode: mode) else { return nil }
        noteShadowTree()
        LayoutInvalidation.childrenChanged(dom.ref(host))
        markStructureChanged()
        setNeedsStyleSubtree(dom.ref(host))
        return root
    }

    func noteShadowTree() {
        guard !state.document.sheets.index.shadows.isUsed else { return }
        state.document.sheets.index.shadows.isUsed = true
        state.document.sheets.index.list.rulesRevision += 1
    }

    func mergeKeyframes(_ newFrames: [String: [Keyframe]]) {
        state.document.sheets.keyframes.merge(newFrames) { _, new in new }
    }

    func setViewport(width: CGFloat, height: CGFloat) {
        let oldWidth: CGFloat = state.layout.viewport.width
        let oldHeight: CGFloat = state.layout.viewport.height
        state.layout.viewport.width = width
        state.layout.viewport.height = height
        if oldWidth != width {
            viewportGeometryPending = true
        }
        if oldWidth != width || oldHeight != height,
            StyleInvalidation.markDependents(nodes, on: .viewport)
        {
            invalidateStyle(fromViewport: true)
        }
    }

    func clearPaintRequest() {
        state.display.paint.isNeeded = false
    }

    func setScroll(_ offset: CGFloat) {
        state.layout.scroll.offset = offset
    }

    func setJSRuntime(_ runtime: JSRuntime?) {
        guard state.runtime.script !== runtime else { return }
        state.runtime.script?.detach()
        state.runtime.script = runtime
    }

    func openScripts() -> JSRuntime {
        if let js { return js }
        let runtime: JSRuntime = JSRuntime(frame: self)
        setJSRuntime(runtime)
        if !allowsStringCompilation(by: nil) { runtime.guardStringCompilation() }
        runtime.openBlankDocument()
        return runtime
    }
    var document: LayoutTree? {
        guard let tree: LayoutTree = state.layout.tree.box?.tree, tree.heightIfUsed(at: tree.rootID) != nil else { return nil }
        return tree
    }

    func withLayoutTree(_ body: (inout LayoutTree) -> Void) {
        guard let box: LayoutBox = state.layout.tree.box else { return }
        body(&box.tree)
    }

    func setLayoutTree(_ tree: LayoutTree?) {
        state.layout.tree.box = tree.map({ LayoutBox($0) })
        state.layout.tree.isDirty = false
        dom.layoutBox = state.layout.tree.box
    }
    private func fit(width: CGFloat, height: CGFloat) {
        if frameWidth != width {
            setViewport(width: width, height: height)
            setNeedsRender()
        } else if frameHeight != height {
            setViewport(width: width, height: height)
            setNeedsLayout()
        }
    }

    private func fitContainer() {
        guard let parentFrame, let element: NodeID = links.element, let tree: LayoutTree = parentFrame.document,
            let id: LayoutID = tree.primaryLayout(for: element)
        else { return }
        fit(width: tree.width(id), height: tree.height(id))
    }

    private func applyLayoutEffects(_ effects: [LayoutEffect]) {
        for effect in effects {
            switch effect {
            case .iframeViewport(let node, let width, let height):
                guard let frame: Frame = DOMRef(id: node, dom: dom).element?.frame,
                    frame.loaded
                else { continue }
                frame.fit(width: width, height: height)
            case .canvasSize(let node, let width, let height, let scale):
                guard let context: CanvasRenderingContext2D = DOMRef(id: node, dom: dom)
                    .element?.canvasContext
                else { continue }
                context.resize(width: width, height: height)
                context.setScale(scale)
            }
        }
    }

    var displayList: [DisplayOp] { state.display.paint.ops }
    var paintEpoch: UInt { state.display.paint.epoch }
    var paintCaches: PaintCacheStore {
        get { state.display.caches }
        set { state.display.caches = newValue }
    }
    var title: String { state.document.meta.title }
    func showDocumentTitle() {
        let title: String = documentTitle
        state.document.meta.title = title.isEmpty ? state.document.meta.url?.toString() ?? "" : title
    }
    var isSecure: Bool { state.document.meta.isSecure }

    var scroll: CGFloat { state.layout.scroll.offset }
    var frameWidth: CGFloat { state.layout.viewport.width }
    var frameHeight: CGFloat { state.layout.viewport.height }
    var loaded: Bool { state.document.meta.loaded }

    private(set) var focus: NodeID? {
        get { state.runtime.interaction.focus }
        set { state.runtime.interaction.focus = newValue }
    }
    var js: JSRuntime! { state.runtime.script }
    var interestTop: CGFloat { state.layout.scroll.interestTop }
    private var interestBottom: CGFloat {
        return state.layout.scroll.interestTop + 4 * state.layout.viewport.height
    }
    private(set) var pageZoom: CGFloat {
        get { state.layout.viewport.zoom }
        set { state.layout.viewport.zoom = newValue }
    }


    func markStructureChanged() {
        state.layout.targets.invalidate()
    }

    var hasScrollElement: Bool { state.runtime.interaction.scrollFocus != nil }

    var maxScroll: CGFloat {
        let documentHeight: CGFloat = document.map({ $0.heightIfUsed(at: $0.rootID) ?? 0 }) ?? 0
        let padded: CGFloat = documentHeight + 2 * VSTEP
        return max(max(padded, state.display.painted.bottom + VSTEP) - frameHeight, 0)
    }

    private var browser: Browser? { tab?.browser }

    init(
        tab: BrowserTab,
        parentID: FrameID?,
        element: NodeID?,
        frameWidth: CGFloat,
        frameHeight: CGFloat
    ) {
        let id: FrameID = tab.reserveFrameID()
        self.links = FrameLinks(
            tab: tab,
            id: id,
            parent: parentID,
            element: element
        )
        self.state = FrameState(
            document: FrameDocumentState(dom: DOMTree()),
            layout: FrameLayoutState(width: frameWidth, height: frameHeight),
            display: FrameDisplayState(),
            runtime: FrameRuntimeState()
        )
        self.state.document.dom.links.tab = tab
        tab.registerFrame(self)
    }

    private func requestAnimationFrame() {
        if let tab { tab.browser?.setNeedsAnimationFrame(tab) }
    }

    func watchLayout() {
        js.watchesLayout = true
        requestAnimationFrame()
    }

    private func scrollMoved() {
        if !state.document.resources.images.lazy.isEmpty || tab?.watchesLayout == true { requestAnimationFrame() }
    }

    // MARK: - Load

    func cancelPageLoad() {
        state.runtime.schedule.pageLoad?.cancel()
        state.runtime.schedule.pageLoad = nil
    }

    func load(_ url: WebURL, payload: String? = nil, kind: NavigationKind = .navigate, fallback: WebURL? = nil) {
        guard let tab, let networkTaskRunner = tab.networkTaskRunner else { return }
        let referrer: WebURL? = effectiveReferrer(for: url)
        let timer: ResourceTimer = ResourceTimer(url, initiator: "navigation")
        let content: RequestContent = RequestContent(payload: payload)

        cancelPageLoad()
        tab.loadStarted()
        state.runtime.schedule.pageLoad = Task { [weak tab] in
            defer { tab?.loadEnded() }
            self.browser?.measure.start("BrowserTab.load")
            defer { self.browser?.measure.stop("BrowserTab.load") }

            self.browser?.measure.start("BrowserTab.load.page")
            let (target, result): (WebURL, Result<(status: Int, headers: [String: String], content: String), any Error>) =
                await networkTaskRunner.schedule(name: "load\(url.toString())") {
                    let first: WebURL = await HTTPFallback.firstAttempt(url, fallback: fallback)
                    let fetched: (WebURL, Result<(status: Int, headers: [String: String], content: String), any Error>) =
                        await self.fetchPage(url: first, referrer: referrer, content: content, (kind, timer))
                    guard first === url, case .failure(let error) = fetched.1,
                        let retry: WebURL = await HTTPFallback.retry(after: error, fallback: fallback)
                    else {
                        return fetched
                    }
                    let retried: (WebURL, Result<(status: Int, headers: [String: String], content: String), any Error>) =
                        await self.fetchPage(url: retry, referrer: referrer, content: content, (kind, timer))
                    if case .success = retried.1 {
                        await HTTPFallback.noteLoaded(retry)
                    }
                    return retried
                }
            self.browser?.measure.stop("BrowserTab.load.page")
            guard !Task.isCancelled else { return }
            state.runtime.schedule.pageLoad = nil
            self.browser?.measure.start("BrowserTab.load.parseHTML")
            profiler.reset()
            let parsedPage: ResourceLoads? = self.parseHTML(url: target, result: result, (kind, timer))
            self.browser?.measure.stop("BrowserTab.load.parseHTML")
            profiler.emitProfile(into: self.browser?.measure, named: "profile.load")
            guard let resources = parsedPage else {
                announceToContainer()
                return
            }
            let runtime: JSRuntime = js
            state.document.resources.network.referrer = referrer?.toString() ?? ""

            self.browser?.measure.start("BrowserTab.load.styles")
            let styleBodies: [(index: Int, url: WebURL, body: String)] = await networkTaskRunner.schedule(name: "fetch-styles") {
                await self.fetchStyles(urls: resources.styleURLs)
            }
            self.browser?.measure.stop("BrowserTab.load.styles")
            guard isShowing(runtime) else { return }

            self.browser?.measure.start("BrowserTab.load.applyStyles")
            self.applyStyles(bodies: styleBodies)
            self.browser?.measure.stop("BrowserTab.load.applyStyles")

            self.browser?.measure.start("BrowserTab.load.scripts")
            let scriptBodies: [(index: Int, url: WebURL, body: String)] = await networkTaskRunner.schedule(name: "fetch-scripts") {
                await self.fetchScripts(urls: resources.scriptURLs)
            }
            self.browser?.measure.stop("BrowserTab.load.scripts")
            guard isShowing(runtime) else { return }

            self.browser?.measure.start("BrowserTab.load.images")
            let images: [(index: Int, image: FetchedImage?)] = await networkTaskRunner.schedule(name: "fetch-images") {
                await self.fetchImages(urls: resources.imageURLs)
            }
            if isShowing(runtime) { self.applyImages(images) }
            self.browser?.measure.stop("BrowserTab.load.images")
            guard isShowing(runtime) else { return }

            self.browser?.measure.start("BrowserTab.load.iframes")
            let blankFrames: [Frame] = self.updateIframes()
            self.browser?.measure.stop("BrowserTab.load.iframes")

            self.browser?.measure.start("BrowserTab.load.exec")
            self.execScripts(url: target, bodies: scriptBodies)
            self.browser?.measure.stop("BrowserTab.load.exec")

            self.announceBlankFrames(blankFrames)
            self.js.finishParsing()
            self.announceStylesheets()
            self.js.finishLoading()

            state.document.meta.loaded = true
            fitContainer()
            announceToContainer()
        }
    }

    private func isShowing(_ runtime: JSRuntime) -> Bool {
        return js === runtime && runtime.isAttached
    }

    // HTML §4.8.5 "iframe load event steps": the element hears about its page in a later task, also
    // when the page could not be fetched.
    private func announceToContainer() {
        guard let tab, let parentFrame, let element: NodeID = links.element, let runtime: JSRuntime = parentFrame.js else { return }
        let task: BrowserTask = BrowserTask(name: "iframeLoad", priority: .low, measure: browser?.measure) { [weak self] in
            guard let self, tab.frame(links.id) === self else { return }
            runtime.dispatchLoad(parentFrame.dom.ref(element))
        }
        tab.taskRunner.scheduleTask(task)
    }

    private typealias Navigation = (kind: NavigationKind, timer: ResourceTimer)

    private func fetchPage(url: WebURL, referrer: WebURL?, content: RequestContent, _ navigation: Navigation) async -> (
        WebURL, Result<(status: Int, headers: [String: String], content: String), Error>
    ) {
        let target: WebURL = await HSTSStore.shared.upgrade(url)
        do {
            let response: (url: WebURL, status: Int, headers: [String: String], content: String) =
                try await Self.page(target).request(
                    referrer: referrer, content: content, bypassingCache: navigation.kind == .reload, timer: navigation.timer
                )
            return (response.url, .success((response.status, response.headers, response.content)))
        } catch {
            return (target, .failure(error))
        }
    }

    // HTML §7.1.7 "create a policy container from a fetch response": a page from a blob has the
    // policies of the page that made it. Saka cannot do that yet, so it does not open one.
    private static func page(_ url: WebURL) throws -> WebURL {
        guard url.scheme != "blob" else { throw URLError(.unsupportedURL) }
        return url
    }

    private func parseHTML(
        url: WebURL, result: Result<(status: Int, headers: [String: String], content: String), Error>, _ navigation: Navigation
    ) -> ResourceLoads? {
        let certErrorCodes: [URLError.Code] = [
            .serverCertificateUntrusted, .serverCertificateHasBadDate,
            .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot,
        ]

        switch result {
        case .failure(let error):
            if let urlError = error as? URLError, certErrorCodes.contains(urlError.code) {
                BrowserTab.showAlert("Certificate Error", "The certificate for \(url.host) is invalid. " + "Your connection may not be private.")
            }
            return nil

        case .success(let (_, headers, body)):
            state.document.meta.isSecure = url.scheme == "https"
            state.layout.scroll.offset = 0
            state.runtime.animation.tween = nil
            state.layout.scroll.interestTop = 0
            setURL(url)
            tab?.pageShown(in: self)
            state.document.resources.network.sandbox = sandboxFromContainer
            tab?.markVisited(url.toString())
            discardChildFrames()
            if let message = frameBlockMessage(headers: headers) {
                print("Blocked iframe", url.toString(), "due to X-Frame-Options")
                return showFrameBlockedPage(message)
            }
            replaceDOM(
                profiler.measure("load.parse", {
                    HTMLParser(body: body).parse()
                })
            )
            state.runtime.animation.activeCount = 0
            state.runtime.interaction.pointed = PointedElements()

            let timing: NavigationTiming = NavigationTiming(kind: navigation.kind, address: url, resource: navigation.timer.finish(for: origin))
            setJSRuntime(profiler.measure("load.jsInit", { JSRuntime(frame: self, navigation: timing) }))

            profiler.measure("load.title", { showDocumentTitle() })

            state.document.resources.stylesheets = StylesheetResources()
            state.document.resources.scripts = ScriptResources()
            if url.scheme == "about", let parentFrame {
                inheritPolicies(of: parentFrame)
            } else {
                state.document.resources.network.referrerPolicy = headers["referrer-policy"] ?? ""
                state.document.resources.network.contentSecurityPolicy = DocumentSecurityPolicy(
                    header: headers["content-security-policy"], url: url, document: nodes
                )
            }
            if !allowsStringCompilation(by: nil) { js.guardStringCompilation() }

            setStyleRules(profiler.measure("load.defaultCss") { defaultStyleSheet })

            let base: WebURL = baseURL
            let (styleURLs, scriptURLs, imageURLs): ([ResourceLoad], [ResourceLoad], [ResourceLoad]) =
            profiler.measure("load.resources", {
                let elements: [ElementRef] = treeToList(nodes).compactMap({ $0.element })
                let styles: [ResourceLoad] = elements
                    .filter({ Self.isStylesheetLink($0) })
                    .enumerated()
                    .compactMap({ (i, link) -> ResourceLoad? in
                        let styleURL: WebURL = self.stylesheetURL(of: link, href: link.attributes["href"]!)
                        let destination: FetchDestination = .style(nonce: self.dom.nonce(of: link.id))
                        guard self.allowedLoad(styleURL, for: destination, by: link.id) else { return nil }
                        return (i, styleURL, self.effectiveReferrer(for: styleURL))
                    })
                let scripts: [ResourceLoad] = Self.externalScripts(in: elements)
                    .enumerated()
                    .compactMap({ (i, node) -> ResourceLoad? in
                        let scriptURL: WebURL = base.resolve(node.attributes["src"]!)
                        let destination: FetchDestination = .script(nonce: self.dom.nonce(of: node.id), isParserInserted: true)
                        guard self.allowedLoad(scriptURL, for: destination, by: node.id) else { return nil }
                        return (i, scriptURL, self.effectiveReferrer(for: scriptURL))
                    })
                let imgs: [ElementRef] = elements.filter({ $0.tag == "img" })
                self.state.document.resources.images.lazy = imgs.filter({ ImageLoading(attributes: $0.attributes) == .lazy }).map(\.id)
                let images: [ResourceLoad] = imgs.enumerated()
                    .filter({ ImageLoading(attributes: $0.element.attributes) == .eager })
                    .compactMap({ (i, img) -> ResourceLoad? in
                        let src: String = img.attributes["src"] ?? ""
                        let imageURL: WebURL = src.isEmpty ? url : Self.imageAddress(src, on: base)
                        guard self.allowedLoad(imageURL, for: .image, by: img.id) else { return nil }
                        return (i, imageURL, self.effectiveReferrer(for: imageURL))
                    })
                return (styles, scripts, images)
            })

            return ResourceLoads(styleURLs: styleURLs, scriptURLs: scriptURLs, imageURLs: imageURLs)
        }
    }

    private func fetchStyles(urls: [ResourceLoad]) async -> [(index: Int, url: WebURL, body: String)] {
        typealias Response = (url: WebURL, status: Int, headers: [String: String], content: String)
        let runtime: JSRuntime? = js
        var result: [(index: Int, url: WebURL, body: String)] = []
        await withTaskGroup(of: (Int, ResourceTimer?, WebURL, Response?).self) { group in
            for (i, styleURL, ref) in urls {
                let timer: ResourceTimer? = ResourceTimer.make(for: styleURL, initiator: "link")
                group.addTask {
                    return (i, timer, styleURL, try? await styleURL.request(referrer: ref, timer: timer))
                }
            }
            for await (i, timer, styleURL, response) in group {
                report(timer, to: runtime)
                guard let response,
                    BrowserTab.isUsableStylesheet(status: response.status, headers: response.headers, url: styleURL)
                else { continue }
                result.append((i, styleURL, response.content))
            }
        }
        return result
    }

    private func applyStyles(bodies: [(index: Int, url: WebURL, body: String)]) {
        for (_, styleURL, body) in bodies {
            state.document.resources.stylesheets.texts[styleURL.toString()] = body
        }
        appendPageStylesheets(textOf: { [self] (styleURL: WebURL) -> String? in
            state.document.resources.stylesheets.texts[styleURL.toString()]
        })
    }

    private func fetchScripts(urls: [ResourceLoad]) async -> [(index: Int, url: WebURL, body: String)] {
        typealias Response = (url: WebURL, status: Int, headers: [String: String], content: String)
        let runtime: JSRuntime? = js
        var result: [(index: Int, url: WebURL, body: String)] = []
        await withTaskGroup(of: (Int, ResourceTimer?, WebURL, Response?).self) { group in
            for (i, scriptURL, ref) in urls {
                let timer: ResourceTimer? = ResourceTimer.make(for: scriptURL, initiator: "script")
                group.addTask {
                    return (i, timer, scriptURL, (try? await scriptURL.request(referrer: ref, timer: timer)))
                }
            }
            for await (i, timer, scriptURL, response) in group {
                report(timer, to: runtime)
                guard let response,
                    BrowserTab.isExecutableScript(status: response.status, headers: response.headers, url: scriptURL)
                else { continue }
                result.append((i, scriptURL, response.content))
            }
        }
        return result
    }

    private func execScripts(
        url: WebURL,
        bodies: [(index: Int, url: WebURL, body: String)]
    ) {
        let elements: [ElementRef] = treeToList(nodes).compactMap({ $0.element })
        let externalScripts: [ElementRef] = Self.externalScripts(in: elements)
        let inlineScripts: [ElementRef] = elements.filter({ Self.isInlineScript($0) && !Self.scriptText(of: $0).isEmpty })
        state.document.resources.scripts.started.formUnion((externalScripts + inlineScripts).map(\.id))
        let fetched: [Int: (index: Int, url: WebURL, body: String)] = Dictionary(uniqueKeysWithValues: bodies.map({ ($0.index, $0) }))
        // HTML §4.12.1.1 "execute the script element": a script that could not be fetched
        // gets an error event, any other external script gets a load event once it has run.
        for (index, element) in externalScripts.enumerated() {
            guard let script: (index: Int, url: WebURL, body: String) = fetched[index] else {
                js.dispatchError(element.ref)
                continue
            }
            let address: String = script.url.toString()
            js.run(script: address, code: script.body, element: element.id, source: address)
            state.document.resources.scripts.loaded.insert(address)
            js.dispatchLoad(element.ref)
        }

        js.defineIDs()

        for element in inlineScripts where dom.isConnected(element.id) {
            runInlineScript(element)
        }

        setNeedsRender()

        if let fragment = url.fragment {
            scrollToFragment(fragment)
        }
    }

    private func runInlineScript(_ element: ElementRef) {
        let code: String = Self.scriptText(of: element)
        let kind: InlineScriptKind = .element(nonce: dom.nonce(of: element.id))
        guard allowsInline(code, as: kind, by: element.id) else { return }
        js.run(script: "inline", code: code, element: element.id, source: url.toString())
    }

    private static func isInlineScript(_ element: ElementRef) -> Bool {
        return element.tag == "script" && element.attributes["src"] == nil && ScriptType.isClassic(element.attributes)
    }

    // DOM §4.4 "child text content"
    private static func scriptText(of element: ElementRef) -> String {
        return element.children.compactMap({ $0.text }).map(\.text).joined()
    }

    private static func externalScripts(in elements: [ElementRef]) -> [ElementRef] {
        return elements.filter({ $0.tag == "script" && $0.attributes["src"] != nil && ScriptType.isClassic($0.attributes) })
    }

    // URL Standard §4.4 "scheme state": a data URL stands for itself.
    private static func imageAddress(_ source: String, on base: WebURL) -> WebURL {
        let source: String = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard source.prefix(5).lowercased() == "data:" else { return base.resolve(source) }
        return WebURL("data:\(source.dropFirst(5))")
    }

    private func fetchImages(urls: [ResourceLoad]) async -> [(index: Int, image: FetchedImage?)] {
        let runtime: JSRuntime? = js
        var result: [(index: Int, image: FetchedImage?)] = []
        await withTaskGroup(of: (Int, ResourceTimer?, FetchedImage?).self) { group in
            for (i, imageURL, ref) in urls {
                let timer: ResourceTimer? = ResourceTimer.make(for: imageURL, initiator: "img")
                group.addTask(operation: {
                    return await (i, timer, self.decodeImage(url: imageURL, referrer: ref, timer: timer))
                })
            }
            for await (i, timer, image) in group {
                report(timer, to: runtime)
                result.append((index: i, image: image))
            }
        }
        return result
    }

    private nonisolated func decodeImage(url: WebURL, referrer: WebURL?, timer: ResourceTimer?) async -> FetchedImage? {
        guard let (_, headers, data, addresses) = try? await url.requestRawBytes(referrer: referrer, timer: timer) else { return nil }
        return ImageFile.decode(data, contentType: headers["content-type"], path: url.path).map({ FetchedImage(image: $0, addresses: addresses) })
    }

    // MARK: - Timing

    func report(_ timer: ResourceTimer?) {
        report(timer, to: js)
    }

    private func report(_ timer: ResourceTimer?, to runtime: JSRuntime?) {
        guard let timer: ResourceTimer, let runtime: JSRuntime else { return }
        runtime.addResource(timer.finish(for: origin))
    }

    private func show(_ fetched: FetchedImage?, in element: ElementRef) {
        element.pageImage = fetched.map({ PageImage(image: $0.image, isReadable: canRead(imageFrom: $0.addresses)) })
            ?? BrokenImage.replacement(for: element.attributes).map({ PageImage(image: $0, isReadable: false) })
    }

    // HTML §4.12.5.6 and Fetch §2.2.6: one address of another origin on the way is enough.
    func canRead(imageFrom addresses: [WebURL]) -> Bool {
        return !addresses.isEmpty && addresses.allSatisfy({ (address: WebURL) -> Bool in
            address.scheme == "data" || origin.isOrigin(of: address) || address.blobEntry.map({ $0.origin.isSameOrigin(as: origin) }) == true
        })
    }

    private func applyImages(_ images: [(index: Int, image: FetchedImage?)]) {
        let elements: [ElementRef] = treeToList(nodes).compactMap({ $0.element })
        let imgs: [ElementRef] = elements.filter({ $0.tag == "img" })
        for (i, image) in images where i < imgs.count {
            show(image, in: imgs[i])
            LayoutInvalidation.imageChanged(imgs[i].ref)
        }
    }

    private func loadLazyImages() {
        guard let tab, let runner = tab.networkTaskRunner, let base = baseURL else { return }
        let region: ImageLoadingRegion = ImageLoadingRegion(
            scroll: scroll,
            viewportHeight: frameHeight,
            margin: frameHeight
        )
        var remaining: [NodeID] = []
        for id in state.document.resources.images.lazy {
            let ref: DOMRef = DOMRef(id: id, dom: dom)
            guard let el = ref.element, el.image == nil,
                let tree: LayoutTree = ref.dom.layoutBox?.tree,
                let layoutID: LayoutID = ref.layoutID,
                region.contains(CommittedGeometry.read({ tree.absoluteBounds(layoutID) }))
            else {
                remaining.append(id)
                continue
            }
            let src: String = el.attributes["src"] ?? ""
            let imageURL: WebURL = src.isEmpty ? base : Self.imageAddress(src, on: base)
            guard allowedRequest(imageURL, for: .image) else { continue }
            let referrer: WebURL? = effectiveReferrer(for: imageURL)
            let timer: ResourceTimer? = ResourceTimer.make(for: imageURL, initiator: "img")
            let runtime: JSRuntime? = js
            tab.loadStarted()
            Task { @MainActor [weak tab] in
                defer { tab?.loadEnded() }
                let image: FetchedImage? = await runner.schedule(name: "lazy-image", {
                    await self.decodeImage(url: imageURL, referrer: referrer, timer: timer)
                })
                self.report(timer, to: runtime)
                guard let el = ref.element else { return }
                self.show(image, in: el)
                LayoutInvalidation.imageChanged(ref)
                self.setNeedsLayout()
            }
        }
        state.document.resources.images.lazy = remaining
    }

    private func loadBackgroundImages(_ nodes: [DOMRef]) {
        guard let tab, let runner = tab.networkTaskRunner, let base = baseURL else { return }

        var order: [String] = []
        var urlByKey: [String: WebURL] = [:]
        var elementsByKey: [String: [ElementRef]] = [:]

        for node in nodes {
            guard let el = node.element,
                let raw: String = el.style.computed.visual.background.image
            else { continue }

            if el.backgroundImageSource != raw {
                el.backgroundImage = nil
                el.backgroundImageSource = raw
            }

            let resolved: WebURL = Self.imageAddress(raw, on: base)
            guard allowedRequest(resolved, for: .image) else { continue }
            let key: String = resolved.toString()
            if urlByKey[key] == nil {
                order.append(key)
                urlByKey[key] = resolved
            }
            elementsByKey[key, default: []].append(el)
        }

        for key in order {
            let elements: [ElementRef] = elementsByKey[key] ?? []
            if let cached: any BrowserImage = state.document.resources.images.backgroundCache[key] {
                for el in elements { el.backgroundImage = cached }
                continue
            }
            guard !state.document.resources.images.requestedBackgrounds.contains(key), let resolved = urlByKey[key] else {
                continue
            }
            state.document.resources.images.requestedBackgrounds.insert(key)
            let referrer: WebURL? = effectiveReferrer(for: resolved)
            let timer: ResourceTimer? = ResourceTimer.make(for: resolved, initiator: "css")
            let runtime: JSRuntime? = js
            tab.loadStarted()
            Task { @MainActor [weak tab] in
                defer { tab?.loadEnded() }
                let image: (any BrowserImage)? = await runner.schedule(name: "bg-image", {
                    await self.decodeImage(url: resolved, referrer: referrer, timer: timer)?.image
                })
                self.report(timer, to: runtime)
                guard let image else { return }
                self.state.document.resources.images.backgroundCache[key] = image
                for el in elements where el.dom.contains(el.id) { el.backgroundImage = image }
                self.setNeedsPaint()
            }
        }
    }

    func syncIframes() {
        announceBlankFrames(updateIframes())
    }

    // HTML §4.8.5: setting src loads the page again, even when the address stays the same.
    func iframeSourceChanged(_ iframe: NodeID) {
        dom.side.embeds.frameSources[iframe] = nil
        syncIframes()
    }

    private func updateIframes() -> [Frame] {
        guard let tab else { return [] }

        var live: Set<NodeID> = []
        var added: [IframeSource] = []
        var changed: [IframeSource] = []
        for id in dom.side.embeds.iframes {
            profiler.count("iframes.examined")
            guard dom.isConnected(id), let iframe: ElementRef = dom.ref(id).element else { continue }
            let source: IframeSource = iframeSource(of: iframe)
            guard source.isBlank || allowedRequest(source.address, for: .frame) else {
                print("Blocked iframe", source.address.toString(), "due to CSP")
                continue
            }
            live.insert(id)
            if iframe.frame == nil {
                added.append(source)
            } else if iframe.frameSource != source.attribute {
                changed.append(source)
            }
        }

        let gone: [Frame] = tab.allFrames.filter({ (frame: Frame) -> Bool in
            frame.links.parent == links.id && frame.links.element.map({ !live.contains($0) }) ?? true
        })
        if !gone.isEmpty { js?.rememberFrames() }
        for child in gone { unload(child) }

        if added.count > 1 {
            added.sort(by: {
                dom.treeIndexPath(of: $0.iframe.id).lexicographicallyPrecedes(dom.treeIndexPath(of: $1.iframe.id))
            })
        }
        let blank: [Frame] = added.compactMap({ (source: IframeSource) -> Frame? in
            openIframe(source, in: tab)
            return source.isBlank ? source.iframe.frame : nil
        })
        if !gone.isEmpty || !added.isEmpty {
            markStructureChanged()
            js?.defineFrames()
        }
        for source in changed {
            source.iframe.frameSource = source.attribute
            source.iframe.frame?.load(source.address)
        }
        return blank
    }

    // HTML §4.8.5 "shared attribute processing steps for iframe and frame elements": an address that
    // is missing, empty, unreadable, or already open here or above gives a blank page.
    private func iframeSource(of iframe: ElementRef) -> IframeSource {
        let attribute: String = iframe.attributes["src"] ?? ""
        let resolved: WebURL? = attribute.isEmpty ? nil : URLParts.resolve(attribute, base: baseURL?.toString() ?? "")
        let address: WebURL? = resolved.flatMap({ isOpenHereOrAbove($0) ? nil : $0 })
        return IframeSource(iframe: iframe, attribute: attribute, address: address ?? WebURL("about:blank"))
    }

    // HTML §7.3.1.3 "create a new child navigable": every frame starts with a blank page, and keeps
    // the same window for the pages after it.
    private func openIframe(_ source: IframeSource, in tab: BrowserTab) {
        let child: Frame = Frame(
            tab: tab,
            parentID: links.id,
            element: source.iframe.id,
            frameWidth: 0,
            frameHeight: 0
        )
        child.pageZoom = pageZoom
        source.iframe.frame = child
        source.iframe.frameSource = source.attribute
        child.setURL(source.isBlank ? source.address : WebURL("about:blank"))
        child.replaceDOM(HTMLParser(body: "<html><head></head><body></body></html>").parse())
        child.state.document.resources.network.sandbox = child.sandboxFromContainer
        child.inheritPolicies(of: self)
        child.state.document.resources.network.referrer = url?.toString() ?? ""
        if source.isBlank {
            child.showBlankDocument()
        } else {
            child.load(source.address)
        }
    }

    private func showBlankDocument() {
        setStyleRules(defaultStyleSheet)
        state.document.meta.loaded = true
        _ = openScripts()
        setNeedsRender()
    }

    // HTML §7.1.7: a blank page takes over the policies of the page that made it.
    private func inheritPolicies(of creator: Frame) {
        let policies: NetworkPolicy = creator.state.document.resources.network
        state.document.resources.network.referrerPolicy = policies.referrerPolicy
        state.document.resources.network.contentSecurityPolicy = policies.contentSecurityPolicy.inherited
    }

    // HTML §4.8.5 "process the iframe attributes": a new blank frame sends its load event at once,
    // and a listener may already change the frames again.
    private func announceBlankFrames(_ frames: [Frame]) {
        for child in frames {
            guard let tab, tab.frame(child.links.id) === child, let element: NodeID = child.links.element else { continue }
            js?.dispatchLoad(dom.ref(element))
        }
    }

    private func close() {
        cancelPageLoad()
        js?.detach()
    }

    private func unload(_ frame: Frame) {
        if let element = frame.frameElement, let parentDOM = frame.parentFrame?.dom {
            parentDOM.side.embeds.frames.removeValue(forKey: element)
            parentDOM.side.embeds.frameSources.removeValue(forKey: element)
        }
        frame.discardChildFrames()
        frame.close()
        tab?.removeFrame(frame.links.id)
        if let tab, tab.frame(tab.focusedFrameID) == nil {
            tab.setFocusedFrame(self)
        }
    }

    private func discardChildFrames() {
        guard let tab else { return }
        let children: [Frame] = tab.allFrames.filter({ $0.links.parent == links.id })
        for child in children {
            child.discardChildFrames()
            child.close()
            tab.removeFrame(child.links.id)
        }
        if tab.frame(tab.focusedFrameID) == nil {
            tab.setFocusedFrame(self)
        }
    }

    // HTML §7.4.2.2: the page around a new iframe is the one that asks for its content.
    func effectiveReferrer(for targetURL: WebURL) -> WebURL? {
        let client: Frame = referrerClient
        return client.url.flatMap({ client.referrerPolicy.referrer(from: $0, to: targetURL) })
    }

    func requestSettings(for script: NodeID?) -> ScriptRequestSettings {
        let client: Frame = referrerClient
        let policy: ContentSecurityPolicyList = state.document.resources.network.contentSecurityPolicy.list(for: script)
        return ScriptRequestSettings(address: client.url, origin: origin, policy: policy, referrerPolicy: client.referrerPolicy)
    }

    private var referrerClient: Frame { url?.scheme == "about" ? parentFrame?.referrerClient ?? self : self }

    var referrerPolicy: ReferrerPolicy { ReferrerPolicy(header: state.document.resources.network.referrerPolicy) }

    var documentReferrer: String { state.document.resources.network.referrer }

    // File API §8.3.2: a blob can only be fetched from the storage partition that made its address.
    // Saka uses the origin for that.
    func allowedRequest(_ url: WebURL, for destination: FetchDestination, by element: NodeID? = nil) -> Bool {
        let isOwnBlob: Bool = url.blobEntry.map({ $0.origin.isSameOrigin(as: origin) }) ?? true
        return isOwnBlob && state.document.resources.network.contentSecurityPolicy.list(for: element).allows(url, for: destination)
    }

    private func allowedLoad(_ url: WebURL, for destination: FetchDestination, by element: NodeID) -> Bool {
        guard allowedRequest(url, for: destination, by: element) else {
            print("Blocked", url.toString(), "due to CSP")
            return false
        }
        return true
    }

    func attributeChanged(_ name: String, of element: NodeID) {
        state.document.resources.network.contentSecurityPolicy.attributeChanged(name, of: element)
    }

    func allowsInline(_ code: String, as kind: InlineScriptKind, by element: NodeID) -> Bool {
        guard state.document.resources.network.contentSecurityPolicy.list(for: element).allows(code, as: kind) else {
            print("Blocked inline script due to CSP")
            return false
        }
        return true
    }

    func allowsStringCompilation(by script: NodeID?) -> Bool {
        return state.document.resources.network.contentSecurityPolicy.list(for: script).allowsStringCompilation
    }

    func allowsTrustedTypePolicy(_ name: String, isTaken: Bool, by script: NodeID?) -> Bool {
        return state.document.resources.network.contentSecurityPolicy.list(for: script).allowsTrustedTypePolicy(name, isTaken: isTaken)
    }

    private func frameBlockMessage(headers: [String: String]) -> String? {
        guard let parentFrame else { return nil }
        let options: XFrameOptions = XFrameOptions(header: headers["x-frame-options"])

        var ancestorOrigins: [String] = []
        var ancestor: Frame? = parentFrame
        while let frame = ancestor {
            ancestorOrigins.append(frame.origin.serialized)
            ancestor = frame.parentFrame
        }

        guard !options.allowsEmbedding(documentOrigin: url.serializedOrigin, ancestorOrigins: ancestorOrigins)
            else { return nil }

        return "This content is blocked. Visit \(url.origin()) to view it."
    }

    private func showFrameBlockedPage(_ message: String) -> ResourceLoads {
        replaceDOM(
            HTMLParser(body: """
                <html>
                <body><p>\(message)</p></body>
                </html>
                """).parse()
        )
        state.document.resources.network = NetworkPolicy()
        state.document.resources.network.sandbox = .origin
        setJSRuntime(JSRuntime(frame: self))
        state.document.meta.title = "Blocked"
        setStyleRules(defaultStyleSheet)
        return ResourceLoads(styleURLs: [], scriptURLs: [], imageURLs: [])
    }

    // HTML §13.2.6.4.4: a script in markup that a page sets with innerHTML never runs.
    func skipScripts(in root: DOMRef) {
        let scripts: [NodeID] = dom.descendants(of: root.id, tag: "script")
        state.document.resources.scripts.started.formUnion(scripts)
    }

    // HTML §4.12.1.1 "prepare the script element": a script starts once, when it is connected
    // and has a source or text. Text added to a script starts the script around it.
    func runNewScripts(in root: DOMRef) {
        let start: DOMRef = root.parent.flatMap({ $0.element?.tag == "script" ? $0 : nil }) ?? root
        guard dom.isConnected(start.id) else { return }
        for node in shadowIncludingTree(start) {
            guard let el = node.element, el.tag == "script", ScriptType.isClassic(el.attributes),
                !state.document.resources.scripts.started.contains(el.id),
                dom.isConnected(el.id)
            else { continue }
            guard let src = el.attributes["src"] else {
                guard !Self.scriptText(of: el).isEmpty else { continue }
                state.document.resources.scripts.started.insert(el.id)
                runInlineScript(el)
                continue
            }
            let scriptURL: WebURL = baseURL.resolve(src)
            let urlStr: String = scriptURL.toString()
            guard !state.document.resources.scripts.loaded.contains(urlStr) else { continue }
            state.document.resources.scripts.started.insert(el.id)
            let ran: Bool = runScript(el, from: scriptURL)
            announceScript(el, ran: ran)
        }
    }

    private func runScript(_ element: ElementRef, from scriptURL: WebURL) -> Bool {
        let destination: FetchDestination = .script(nonce: dom.nonce(of: element.id), isParserInserted: false)
        guard allowedRequest(scriptURL, for: destination, by: js.currentScript) else {
            print("Blocked script", scriptURL.toString(), "due to CSP")
            return false
        }
        let timer: ResourceTimer? = ResourceTimer.make(for: scriptURL, initiator: "script")
        let response: (url: WebURL, status: Int, headers: [String: String], content: String)? = scriptURL.requestSync(timer: timer)
        report(timer)
        guard let (_, status, headers, body) = response,
            BrowserTab.isExecutableScript(status: status, headers: headers, url: scriptURL)
        else { return false }
        let address: String = scriptURL.toString()
        state.document.resources.scripts.loaded.insert(address)
        js.run(script: address, code: body, element: element.id, source: address)
        return true
    }

    private func announceScript(_ element: ElementRef, ran: Bool) {
        let page: DOMTree = dom
        Task { @MainActor [weak self] in
            guard let self, dom === page else { return }
            if ran {
                js.dispatchLoad(element.ref)
            } else {
                js.dispatchError(element.ref)
            }
        }
    }

    // HTML §4.2.6: a style element's style block is updated when the element becomes
    // connected or disconnected, or when its children changed steps run. Saka reloads
    // the page's sheets only for DOM edits that reach a style element or a stylesheet link.
    func touchesStylesheets(_ node: DOMRef) -> Bool {
        var current: DOMRef? = node
        while let ancestor = current {
            if ancestor.element?.tag == "style" { return true }
            current = ancestor.parent
        }
        return shadowIncludingTree(node).contains(where: { (candidate: DOMRef) -> Bool in
            guard let el = candidate.element else { return false }
            return el.tag == "style" || Self.isStylesheetLink(el)
        })
    }

    private static func isStylesheetLink(_ element: ElementRef) -> Bool {
        return element.tag == "link" && element.attributes["rel"] == "stylesheet" && element.attributes["href"] != nil
    }

    private func stylesheetURL(of link: ElementRef, href: String) -> WebURL {
        return state.document.resources.stylesheets.address(of: link.id, href: href, base: baseURL)
    }

    func reloadStylesheets() {
        setStyleRules(defaultStyleSheet)
        appendPageStylesheets(textOf: { [self] (styleURL: WebURL) -> String? in stylesheetText(at: styleURL) })
        StyleInvalidation.markDocument(nodes)
        guard !stylesheetsToAnnounce().isEmpty else { return }
        let page: DOMTree = dom
        Task { @MainActor [weak self] in
            guard let self, dom === page else { return }
            announceStylesheets()
        }
    }

    private func appendPageStylesheets(textOf text: (WebURL) -> String?) {
        for element: ElementRef in shadowIncludingTree(nodes).compactMap({ $0.element }) {
            if element.tag == "style" {
                appendStylesheet(Self.scriptText(of: element), of: element)
            } else if Self.isStylesheetLink(element), let href: String = element.attributes["href"] {
                let styleURL: WebURL = stylesheetURL(of: element, href: href)
                guard allowedRequest(styleURL, for: .style(nonce: dom.nonce(of: element.id)), by: element.id),
                    let css: String = text(styleURL)
                else { continue }
                appendStylesheet(css, of: element)
            }
        }
    }

    var stylesheetVersion: String {
        return "\(dom.revision) \(state.document.resources.stylesheets.texts.count)"
    }

    func stylesheetSource(of id: NodeID) -> String? {
        guard dom.isConnected(id), let element: ElementRef = dom.ref(id).element else { return nil }
        if element.tag == "style" { return Self.scriptText(of: element) }
        guard Self.isStylesheetLink(element), let href: String = element.attributes["href"] else { return nil }
        return state.document.resources.stylesheets.texts[stylesheetURL(of: element, href: href).toString()]
    }

    func stylesheetEdited(_ id: NodeID) {
        state.document.resources.stylesheets.edits.note(id)
        setNeedsRender()
    }

    private func applyStylesheetEdits() {
        for id: NodeID in state.document.resources.stylesheets.edits.takePending() {
            guard let source: String = stylesheetSource(of: id) else { continue }
            state.document.resources.stylesheets.edits.set(js.stylesheetText(of: dom.ref(id)), insteadOf: source, for: id)
        }
        reloadStylesheets()
    }

    private func appendStylesheet(_ source: String, of element: ElementRef) {
        let css: String = state.document.resources.stylesheets.edits.text(of: element.id, source: source)
        let media: MediaQuery? = element.attributes["media"].map({ MediaQuery.parse($0) })
        guard media?.isNever != true else { return }
        let parsed: (rules: [RuleIndex.Rule], keyframes: [String : [Keyframe]]) = CSSParser(css, media: media).parse()
        guard let tree: NodeID = dom.shadowRoot(around: element.id) else {
            appendStyleRules(parsed.rules)
            mergeKeyframes(parsed.keyframes)
            return
        }
        state.document.sheets.index.shadows.trees[tree, default: ShadowTreeStyles()].rules += parsed.rules
        state.document.sheets.index.shadows.trees[tree]?.keyframes.merge(parsed.keyframes) { _, new in new }
    }

    private func stylesheetsToAnnounce() -> [ElementRef] {
        return shadowIncludingTree(nodes).compactMap({ $0.element }).filter({ (element: ElementRef) -> Bool in
            guard Self.isStylesheetLink(element), !state.document.resources.stylesheets.announced.contains(element.id),
                let href: String = element.attributes["href"]
            else { return false }
            let styleURL: WebURL = stylesheetURL(of: element, href: href)
            return state.document.resources.stylesheets.texts[styleURL.toString()] != nil
        })
    }

    private func announceStylesheets() {
        guard js != nil else { return }
        for element: ElementRef in stylesheetsToAnnounce()
        where state.document.resources.stylesheets.announced.insert(element.id).inserted {
            js.dispatchLoad(element.ref)
        }
    }

    private func stylesheetText(at styleURL: WebURL) -> String? {
        let key: String = styleURL.toString()
        if let body: String = state.document.resources.stylesheets.texts[key] {
            return body
        }
        let timer: ResourceTimer? = ResourceTimer.make(for: styleURL, initiator: "link")
        let response: (url: WebURL, status: Int, headers: [String: String], content: String)? = styleURL.requestSync(timer: timer)
        report(timer)
        guard let (_, status, headers, body) = response,
            BrowserTab.isUsableStylesheet(status: status, headers: headers, url: styleURL)
        else {
            return nil
        }
        state.document.resources.stylesheets.texts[key] = body
        return body
    }

    // MARK: - Render

    var isLayoutInFlight: Bool { layoutInFlight }
    var installedLayoutSize: Size { layoutSize }
    var needsPaint: Bool { state.display.paint.isNeeded }

    var layoutBlocksPaint: Bool {
        return layoutInFlight && (!layoutJobMovesViewportOnly || layoutInFlightDirty)
    }

    func render(inBackground: Bool = true) {
        if !state.document.sheets.pending.counters.isEmpty {
            browser?.measure.counter("style.invalidation", state.document.sheets.pending.counters)
            state.document.sheets.pending.counters.removeAll(keepingCapacity: true)
        }
        if !state.document.resources.stylesheets.edits.pending.isEmpty { applyStylesheetEdits() }
        let viewportStyle: Bool = state.document.sheets.pending.byViewport
        let reusableStyle: Bool = viewportStyle
        var layoutChanged: Bool = false
        state.document.sheets.pending.byViewport = false
        state.document.sheets.pending.byOther = false
        let stylesDirty: Bool = nodes.style.isDirty || nodes.style.hasDirtyDescendant
        if stylesDirty || viewportStyle {
            browser?.measure.start("BrowserTab.style")
            profiler.reset()
            defer { profiler.emitProfile(into: browser?.measure, named: "profile.style") }
            defer { browser?.measure.stop("BrowserTab.style") }

            browser?.measure.start("BrowserTab.style.rules")
            if state.document.sheets.index.list.indexedRevision != state.document.sheets.index.list.rulesRevision {
                state.document.sheets.index.list.sorted = CascadeOrder.sorted(state.document.sheets.rules)
                state.document.sheets.index.list.index = RuleIndex(rules: state.document.sheets.index.list.sorted)
                state.document.sheets.index.shadows.buildIndexes(from: state.document.sheets.index.list.sorted)
                state.document.sheets.index.relations = RelationRules(allStyleRules.map({ $0.1 }))
                state.document.sheets.index.media.queries = Set(allStyleRules.compactMap({ $0.0 }))
                state.document.sheets.index.list.indexedRevision = state.document.sheets.index.list.rulesRevision
                profiler.count("style.rules", by: state.document.sheets.index.list.sorted.count)
            }
            browser?.measure.stop("BrowserTab.style.rules")

            browser?.measure.start("BrowserTab.style.has")
            if state.document.sheets.pending.needsHasPrecompute {
                precomputeHas(node: nodes, selectors: allStyleRules.flatMap({ $0.1.hasSelectors }))
                state.document.sheets.pending.needsHasPrecompute = false
            }
            browser?.measure.stop("BrowserTab.style.has")

            browser?.measure.start("BrowserTab.style.relations")
            markRelatedNodes()
            browser?.measure.stop("BrowserTab.style.relations")

            browser?.measure.start("BrowserTab.style.apply")
            let media: MediaFeatures = currentMedia()
            let flipped: Set<MediaQuery> = flippedMediaQueries(media)
            recordMediaMatches(media)
            browser?.measure.start("BrowserTab.style.scope")
            let scoped: (scope: StyleScope?, snapshot: StyleSnapshot?) =
                reusableStyle ? scopedStyleScope(flipped) : (nil, nil)
            let scope: StyleScope? = scoped.scope
            profiler.count(scope == nil ? "style.scope.none" : "style.scope.used")
            browser?.measure.stop("BrowserTab.style.scope")
            profiler.count("style.flipped.queries", by: flipped.count)
            profiler.count("style.scope.direct", by: scope?.direct.count ?? 0)
            let cascade: StyleCascade = StyleCascade(
                rules: treeRules,
                media: media,
                scope: scope
            )
            if scope?.isEmpty != true || stylesDirty {
                let snapshot: StyleSnapshot = scoped.snapshot ?? cachedStyleSnapshot()
                applyStyle(node: nodes, cascade: cascade, snapshot: snapshot)
            }
            profiler.count("style.applied", by: cascade.appliedNodes.count)
            StyleDiagnostics.begin(
                width: frameWidth,
                viewport: viewportStyle,
                flipped: flipped.count,
                applied: cascade.appliedNodes.count
            )
            browser?.measure.stop("BrowserTab.style.apply")

            browser?.measure.start("BrowserTab.style.diff")
            let animationsBefore: Int = cascade.appliedNodes.reduce(0) { $0 + $1.animations.count }
            var paintedChanged: Bool = false
            var fontChangesByTag: [String: Int] = [:]
            for (appliedIndex, node) in cascade.appliedNodes.enumerated() {
                let old: ComputedStyle = cascade.oldStyle(at: appliedIndex)
                let new: ComputedStyle = node.style.computed
                if old.text.font.size != new.text.font.size {
                    StyleDiagnostics.fontChange(
                        node: node,
                        from: old.text.font.size,
                        to: new.text.font.size
                    )
                    fontChangesByTag[node.element?.tag ?? "text", default: 0] += 1
                }
                if Self.paintStyleChanged(old: old, new: new) {
                    paintedChanged = true
                }
                if node.style.hasLayoutChanges {
                    layoutChanged = true
                }
                if old.layout.display != new.layout.display
                    || old.layout.overflow != new.layout.overflow
                {
                    markStructureChanged()
                }
                let newAnimations: [StyleProperty: any Animation] = StyleTransitions.diff(
                    node: node,
                    oldStyle: old,
                    newStyle: new
                )
                for (property, animation) in newAnimations {
                    node.animations[.property(property)] = animation
                }
                noteTransform(of: node)
            }
            for (tag, count) in fontChangesByTag {
                browser?.measure.counter("style.font-size.changed.\(tag)", ["count": count])
            }
            if paintedChanged {
                state.display.paint.isNeeded = true
            }
            browser?.measure.stop("BrowserTab.style.diff")

            browser?.measure.start("BrowserTab.style.keyframes")
            if !state.document.sheets.keyframes.isEmpty || state.document.sheets.index.shadows.isUsed {
                for node in cascade.appliedNodes {
                    guard let animDecl = node.style.unknownValue("animation"),
                        let playback = KeyframePlayback.parse(animDecl),
                        let frames = keyframes(playback.name, for: node.id)
                    else { continue }
                    let key: AnimationKey = .keyframes(playback.name)
                    guard node.animations[key] == nil else { continue }
                    if let anim = KeyframeAnimation.make(frames: frames, playback: playback)
                    {
                        node.animations[key] = anim
                    }
                }
            }
            browser?.measure.stop("BrowserTab.style.keyframes")

            state.runtime.animation.activeCount += cascade.appliedNodes.reduce(0) { $0 + $1.animations.count } - animationsBefore

            browser?.measure.start("BrowserTab.style.visited")
            if tab?.hasVisitedURLs == true {
                for node in cascade.appliedNodes {
                    guard let el = node.element, el.tag == "a",
                        let href = el.attributes["href"]
                    else {
                        continue
                    }
                    let isVisited: Bool = tab?.hasVisited(baseURL.resolve(href).toString()) == true
                    guard isVisited != dom.element(node.id)?.slots.isVisitedLink else { continue }
                    dom.setVisitedLink(isVisited, of: node.id)
                    node.style.noteRepaint()
                    state.display.paint.isNeeded = true
                }
            }
            browser?.measure.stop("BrowserTab.style.visited")

            loadBackgroundImages(cascade.appliedNodes)
            emitStyleProfileCounters()
        }

        if state.layout.tree.isDirty && !layoutChanged && !viewportStyle
            && !state.layout.tree.forced && !viewportGeometryPending,
            state.layout.tree.box?.tree.documentNeedsLayout(counting: false) == false
        {
            state.layout.tree.isDirty = false
            state.layout.tree.forced = false
        }

        if inBackground, state.layout.tree.isDirty, browser?.usesAsyncLayout == true {
            if !layoutInFlight {
                startAsyncLayout(stylesDirty: stylesDirty, viewportStyle: viewportStyle)
            }
            return
        }

        if state.layout.tree.isDirty {
            browser?.measure.start("BrowserTab.layout")
            profiler.reset()
            defer { profiler.emitProfile(into: browser?.measure, named: "profile.layout") }
            defer { browser?.measure.stop("BrowserTab.layout") }
            let inputs: LayoutInputs = resolveLayoutInputs(
                stylesDirty: stylesDirty,
                viewportStyle: viewportStyle,
                synchronous: true
            ).inputs
            let box: LayoutBox = profiler.measure("layout.prepare", {
                let box: LayoutBox
                if let existing = state.layout.tree.box, existing.tree.dom === dom,
                    browser?.forceFullLayout != true
                {
                    box = existing
                } else {
                    box = LayoutBox(LayoutTree(
                        dom: dom,
                        root: dom.root,
                        inputs: inputs
                    ))
                    state.layout.targets.invalidate()
                    state.display.caches = PaintCacheStore()
                }
                state.layout.tree.box = box
                dom.layoutBox = box
                box.tree.refreshInputs(inputs)
                if viewportGeometryPending {
                    box.tree.markDocumentGeometryDirty()
                    viewportGeometryPending = false
                }
                return box
            })
            profiler.measure("layout.document", {
                box.tree.layoutDocument(
                    viewport: Size(width: frameWidth, height: frameHeight),
                    zoom: 1.0,
                    pageZoom: pageZoom
                )
            })
            layoutSize = Size(width: frameWidth, height: frameHeight)
            profiler.measure("layout.effects", {
                applyLayoutEffects(box.tree.takeEffects())
            })
            let removed: Set<LayoutID>
            if box.tree.needsSweep {
                removed = profiler.measure("layout.sweep", {
                    box.tree.sweepUnreachable()
                })
            } else {
                profiler.count("layout.sweep.skipped")
                removed = []
            }
            if !removed.isEmpty {
                state.display.composite.updates = state.display.composite.updates
                    .filter({ box.tree.primaryLayout(for: $0.key) != nil })
                state.display.caches.prune(removing: removed)
            }
            state.layout.tree.isDirty = false
            state.layout.tree.forced = false
            #if DEBUG
            if state.runtime.schedule.debugDumpDependencies {
                dumpDependencies(box.tree, box.tree.rootID)
            }
            #endif
            browser?.measure.start("BrowserTab.rebuildScrollTargets")
            let revision: UInt64 = state.layout.targets.revision
            if updateScrollTargets(box.tree, removed: removed, revision: revision) {
                profiler.count("scrollTargets.rebuilt")
            } else {
                profiler.count("scrollTargets.reused")
            }
            browser?.measure.stop("BrowserTab.rebuildScrollTargets")

            tab?.needsAccessibility = true
            state.display.paint.isNeeded = true
        }

        resolveHover()
        resolveCursor()

        requestAnimationFrame()
    }

    private static func paintStyleChanged(
        old: ComputedStyle,
        new: ComputedStyle
    ) -> Bool {
        return StyleProperty.paintStyle.contains {
            !old.matches(new, for: $0)
        }
    }

    private func windowForScroll() -> PaintWindow {
        let overscan: CGFloat = 2 * frameHeight
        return PaintWindow(
            top: scroll - overscan,
            bottom: scroll + frameHeight + overscan
        )
    }

    private func viewportFitsInPaintedWindow(margin: CGFloat) -> Bool {
        let window: PaintWindow = state.display.painted.window
        guard window != .full else { return true }

        return scroll >= window.top + margin
            && scroll + frameHeight <= window.bottom - margin
    }

    func paint() {
        paint(window: windowForScroll())
    }

    func paint(window: PaintWindow) {
        guard state.display.paint.isNeeded else { return }

        state.display.painted.window = window

        browser?.measure.start("BrowserTab.paint")
        profiler.reset()
        defer {
            profiler.emitProfile(into: browser?.measure, named: "profile.paint")
            browser?.measure.stop("BrowserTab.paint")
        }
        guard let doc = document else { return }

        var list: [DisplayOp] = []
        list.reserveCapacity(state.display.paint.ops.count)
        var session: PaintSession = PaintSession(
            paint: state.display.paint.revision,
            epoch: state.display.paint.epoch,
            window: window
        )
        var builder: PaintSceneBuilder = PaintSceneBuilder()
        let rootFrame: Int = profiler.measure("paint.scene.build", {
            builder.build(root: doc.rootID, tree: doc, frame: self, window: window)
        })
        profiler.count(
            "paint.scene.nodes",
            by: builder.sink.scenes.reduce(0, { (total: Int, scene: PaintFrame) -> Int in
                total + scene.nodes.count
            })
        )
        var pass: PaintPass = PaintPass(
            scene: PaintScene(frames: builder.sink.scenes),
            caches: builder.sink.owners.map({ $0.paintCaches })
        )
        profiler.measure("paint.pass", {
            pass.paint(rootFrame, into: &list, session: &session)
        })
        profiler.count("paint.ops.count", by: list.count)

        for (index, owner) in builder.sink.owners.enumerated() where index != rootFrame {
            owner.paintCaches = pass.caches[index]
        }
        state.display.caches = pass.caches[rootFrame]

        state.display.paint.ops = list
        state.display.painted.bottom = contentBottom
        state.display.paint.revision += 1
        state.display.paint.isNeeded = false
    }

    private var contentBottom: CGFloat {
        return document.map({ $0.selfRect($0.rootID).bottom }) ?? 0
    }

    func nodesKeptByTransforms() -> Set<NodeID>? {
        guard state.runtime.animation.activeCount == 0 else { return nil }
        var kept: Set<NodeID> = []
        for node in transformedNodes {
            var current: NodeID? = node
            while let id: NodeID = current, kept.insert(id).inserted {
                current = dom.flatParent(of: id)
            }
        }
        return kept
    }

    private func noteTransform(of node: DOMRef) {
        if node.style.computed.visual.effects.translation != nil {
            transformedNodes.insert(node.id)
        } else {
            transformedNodes.remove(node.id)
        }
    }

    func runAnimationFrame() {
        guard js != nil else { return }
        browser?.measure.start("BrowserTab.animFrame")
        defer { browser?.measure.stop("BrowserTab.animFrame") }
        browser?.measure.start("BrowserTab.raf")
        js.run(script: "raf", code: "__runRAFHandlers()")
        browser?.measure.stop("BrowserTab.raf")
        var needsAnotherFrame: Bool = false
        state.display.composite.isNeeded = nodes.style.isDirty || state.layout.tree.isDirty || state.display.paint.isNeeded
        var needsLayoutUpdate: Bool = false
        var animationFallbacks: Int = 0
        browser?.measure.start("BrowserTab.animScan")
        let animated: [DOMRef] = state.runtime.animation.activeCount > 0 ? shadowIncludingTree(nodes) : []
        for node in animated {
            for (key, animation) in node.animations {
                let property: StyleProperty = animation.animatedProperty
                if let value = animation.nextValue() {
                    needsAnotherFrame = true
                    node.style.set(value, for: property)
                    if property.affectsLayout, !layoutInFlight {
                        state.layout.tree.box?.tree.noteStyleChange(node.id, property)
                        state.layout.tree.box?.tree.consumeStyleChanges(for: node.id)
                    }
                    if property == .transform || property == .opacity {
                        if let doc = document, let layoutID = node.layoutID,
                            doc.isBlock(layoutID),
                            let style: PaintEffectStyle = paintEffectStyle(
                                node.style.computed,
                                animated: node.animations[.property(.transform)] != nil
                                    || node.animations[.property(.opacity)] != nil
                            )
                        {
                            state.display.composite.updates[node.id] = EffectUpdate(
                                style: style,
                                isAnimatedTransform: node.animations[.property(.transform)] != nil
                            )
                        }
                    } else if property.affectsLayout {
                        if layoutInFlight || document?.documentNeedsLayout() == true {
                            needsLayoutUpdate = true
                        } else {
                            assertionFailure("Animation for \(property.cssName) did not dirty a layout field")
                            LayoutInvalidation.animatedPropertyChanged(node, property: property)
                            needsLayoutUpdate = true
                            animationFallbacks += 1
                        }
                    } else {
                        state.display.composite.isNeededForPaint = true
                        state.display.paint.isNeeded = true
                    }
                } else {
                    if dom.removeAnimation(key, from: node.id) != nil { state.runtime.animation.activeCount -= 1 }
                    if property == .transform {
                        noteTransform(of: node)
                    }
                    state.display.composite.isNeededForPaint = true
                    state.display.paint.isNeeded = true
                }
            }
        }
        browser?.measure.counter("layout.animation.fallback", ["nodes": animationFallbacks])
        browser?.measure.stop("BrowserTab.animScan")

        if state.display.paint.isNeeded {
            setNeedsPaint()
        }

        if needsLayoutUpdate {
            state.display.composite.isNeededForPaint = true
            setNeedsLayout()
        }

        if state.runtime.schedule.needsRender {
            state.runtime.schedule.needsRender = false
            inlineCacheProbe(self, "frame-before-render")
            render()
            releaseRemovedNodesIfDue()
            inlineCacheProbe(self, "frame-after-render")

            if state.runtime.interaction.needsFocusScroll, let f = focus {
                scrollTo(dom.ref(f))
            }
            state.runtime.interaction.needsFocusScroll = false
        }

        if let tween = state.runtime.animation.tween {
            if let value = tween.nextValue() {
                state.layout.scroll.offset = max(0, min(value, maxScroll))
                needsAnotherFrame = true
                checkInterestRegion()
            } else {
                state.runtime.animation.tween = nil
            }
        }

        if !state.document.resources.images.lazy.isEmpty {
            loadLazyImages()
        }

        if needsAnotherFrame {
            requestAnimationFrame()
        }
    }

    private func resolveLayoutInputs(
        stylesDirty: Bool,
        viewportStyle: Bool,
        synchronous: Bool
    ) -> (inputs: LayoutInputs, reused: Bool) {
        let previousInputs: LayoutInputs? = state.layout.tree.box?.tree.inputs
        let pendingChanges: Bool = !(previousInputs?.styleChanges.isEmpty ?? true)
        let keyChanged: Bool = previousInputs?.key.map({ key in
            key.dom != ObjectIdentifier(dom)
                || key.domRevision != dom.revision
                || key.imageRevision != dom.side.images.revision
                || key.styleEpoch != dom.styleEpoch.value
        }) ?? true
        var reusable: LayoutInputs?
        let blockedByPending: Bool = pendingChanges && synchronous
        if !stylesDirty, !viewportStyle, !blockedByPending, !keyChanged, let previousInputs {
            reusable = previousInputs
            profiler.count("layout.inputs.reused", by: previousInputs.nodes.count)
        }
        browser?.measure.counter(
            "layout.inputs.decision",
            [
                "reused": reusable == nil ? 0 : 1,
                "stylesDirty": stylesDirty ? 1 : 0,
                "viewportStyle": viewportStyle ? 1 : 0,
                "pendingChanges": pendingChanges ? 1 : 0,
                "keyChanged": keyChanged ? 1 : 0,
            ]
        )
        let inputs: LayoutInputs = profiler.measure("layout.inputs.build", {
            if let reusable {
                return reusable
            }
            return LayoutInputsBuilder.build(dom: dom, previous: previousInputs)
        })
        return (inputs, reusable != nil)
    }

    private func startAsyncLayout(stylesDirty: Bool, viewportStyle: Bool) {
        browser?.measure.start("layout.async.start")
        defer { browser?.measure.stop("layout.async.start") }
        layoutJobID &+= 1
        let jobID: UInt = layoutJobID
        layoutInFlight = true
        layoutInFlightDirty = false

        browser?.measure.start("layout.async.start.inputs")
        let resolved: (inputs: LayoutInputs, reused: Bool) = resolveLayoutInputs(
            stylesDirty: stylesDirty,
            viewportStyle: viewportStyle,
            synchronous: false
        )
        browser?.measure.stop("layout.async.start.inputs")
        layoutJobMovesViewportOnly = resolved.reused
        browser?.measure.start("layout.async.start.tree")
        let box: LayoutBox
        if let existing: LayoutBox = state.layout.tree.box, existing.tree.dom === dom {
            box = existing
        } else {
            box = LayoutBox(LayoutTree(dom: dom, root: dom.root, inputs: resolved.inputs))
            state.layout.targets.invalidate()
        }
        state.layout.tree.box = box
        dom.layoutBox = box
        browser?.measure.stop("layout.async.start.tree")
        browser?.measure.start("layout.async.start.refresh")
        var tree: LayoutTree = box.tree
        box.startRecordingEdits()
        tree.refreshInputs(resolved.inputs)
        box.tree.dependencies = DependencyIndex()
        let sharedIndex: Bool = !tree.dependencies.hasNoOtherOwner()
        browser?.measure.counter("layout.async.handoff", ["sharedIndex": sharedIndex ? 1 : 0])
        let handoff: LayoutTreeHandoff = LayoutTreeHandoff(consume tree)
        let marksGeometry: Bool = viewportGeometryPending
        viewportGeometryPending = false
        browser?.measure.stop("layout.async.start.refresh")

        let viewport: Size = Size(width: frameWidth, height: frameHeight)
        let pageZoom: CGFloat = self.pageZoom
        layoutJobKey = LayoutJobKey(
            size: viewport,
            zoom: pageZoom,
            targetsRevision: state.layout.targets.revision
        )
        let measure: MeasureTime? = browser?.measure
        let jobFrame: Int? = measure?.frame
        Task.detached(priority: .userInitiated) { [handoff, marksGeometry, viewport, pageZoom, jobID, measure, jobFrame] in
            var tree: LayoutTree = handoff.take()
            let lane: TraceLane? = measure?.beginThreadLane("browser.layout")
            profiler.reset()
            if marksGeometry {
                tree.markDocumentGeometryDirty()
            }
            measure?.start("layout.async.document")
            tree.layoutDocument(viewport: viewport, zoom: 1.0, pageZoom: pageZoom)
            let effects: [LayoutEffect] = tree.takeEffects()
            let removed: Set<LayoutID> = tree.needsSweep ? tree.sweepUnreachable() : []
            measure?.stop("layout.async.document")
            profiler.emitProfile(into: measure, named: "profile.layout", frame: jobFrame)
            lane?.end()
            let result: LayoutTreeHandoff = LayoutTreeHandoff(consume tree)
            await MainActor.run { [weak self] in
                guard let self,
                    self.finishAsyncLayout(result.take(), effects: effects, removed: removed, jobID: jobID)
                else { return }
                self.continueAfterInstall()
            }
        }
    }

    private func finishAsyncLayout(
        _ tree: LayoutTree,
        effects: [LayoutEffect],
        removed: Set<LayoutID>,
        jobID: UInt
    ) -> Bool {
        guard layoutInFlight, layoutJobID == jobID else { return false }
        browser?.measure.start("layout.async.finish")
        defer { browser?.measure.stop("layout.async.finish") }
        layoutInFlight = false
        let job: LayoutJobKey? = layoutJobKey
        layoutJobKey = nil
        guard let job, let box: LayoutBox = state.layout.tree.box, box.tree.dom === dom else {
            return false
        }
        let viewportMoved: Bool = job.isStale(
            currentSize: Size(width: frameWidth, height: frameHeight),
            currentZoom: pageZoom
        )
        layoutSize = job.size
        var retired: LayoutTree = tree
        swap(&box.tree, &retired)
        for edit in box.takeRecordedEdits() {
            LayoutInvalidation.apply(edit, in: dom)
        }
        let disposal: LayoutTreeHandoff = LayoutTreeHandoff(consume retired)
        Task.detached(priority: .utility) { [disposal] in
            _ = disposal.take()
        }
        if viewportMoved {
            browser?.measure.counter("layout.async.superseded", ["width": Int(job.size.width)])
        }
        if !effects.isEmpty {
            applyLayoutEffects(effects)
        }
        if !removed.isEmpty {
            state.display.composite.updates = state.display.composite.updates
                .filter({ box.tree.primaryLayout(for: $0.key) != nil })
            state.display.caches.prune(removing: removed)
        }
        let rebuilt: Bool = updateScrollTargets(
            box.tree,
            removed: removed,
            revision: job.targetsRevision
        )
        browser?.measure.counter("layout.async.scrollTargets", ["rebuilt": rebuilt ? 1 : 0])
        tab?.needsAccessibility = true

        let needsRelayout: Bool = layoutInFlightDirty || viewportMoved
        layoutInFlightDirty = false
        state.layout.tree.isDirty = needsRelayout
        state.layout.tree.forced = needsRelayout
        if needsRelayout {
            state.runtime.schedule.needsRender = true
        }
        state.display.composite.isNeededForPaint = true
        setNeedsPaint()
        return true
    }

    private func continueAfterInstall() {
        if state.layout.tree.isDirty {
            state.runtime.schedule.needsRender = false
            render()
        }
        releaseRemovedNodesIfDue()
        tab?.paintAndCommit()
    }

    // MARK: - Removed nodes

    private func releaseRemovedNodesIfDue() {
        guard dom.isReleaseDue, isLayoutSettled else { return }
        js?.sweepNodes()
    }

    private var isLayoutSettled: Bool {
        return !layoutInFlight && !state.layout.tree.isDirty && state.layout.tree.box?.tree.dom === dom
    }

    func releaseRemovedNodes(keeping reachable: [NodeID]) {
        guard isLayoutSettled, let box: LayoutBox = state.layout.tree.box else { return }
        let dom: DOMTree = self.dom
        var held: [NodeID] = reachable + state.runtime.interaction.pointed.hovered + state.runtime.interaction.pointed.active + dom.side.embeds.frames.keys
        held += [focus, state.runtime.interaction.scrollFocus].compactMap({ $0 }) + (tab?.pointer.nodes(in: self) ?? [])
        if let selection: TextSelection = textSelection {
            held += [selection.anchor, selection.focus].flatMap({ [$0.start.node, $0.end.node] })
        }
        dom.forEachNode({ if box.tree.primaryLayout(for: $0) != nil { held.append($0) } })

        let freed: [NodeID] = dom.release(keeping: held)
        guard !freed.isEmpty else { return }
        profiler.count("dom.nodes.freed", by: freed.count)
        box.tree.forgetInputs(of: freed)
        styleSnapshotCache = nil
        if !state.document.sheets.index.relations.isEmpty { _ = cachedStyleSnapshot() }
        transformedNodes = transformedNodes.filter({ dom.contains($0) })
        state.document.resources.images.lazy.removeAll(where: { !dom.contains($0) })
    }

    // CSSOM View §6: a script that asks for a size gets the one its latest changes lead to.
    func settleLayout() {
        parentFrame?.settleLayout()
        let isStale: Bool = nodes.style.isDirty || nodes.style.hasDirtyDescendant || state.layout.tree.isDirty
            || viewportGeometryPending || state.document.sheets.pending.byViewport
        guard isStale || layoutInFlight else { return }
        if layoutInFlight { abandonBackgroundLayout() }
        render(inBackground: false)
    }

    private func abandonBackgroundLayout() {
        layoutInFlight = false
        layoutInFlightDirty = false
        layoutJobKey = nil
        layoutJobID &+= 1
        state.layout.tree.box = nil
        dom.layoutBox = nil
        state.layout.tree.isDirty = true
        state.layout.tree.forced = true
    }

    func startPendingLayout() {
        guard browser?.usesAsyncLayout == true, !layoutInFlight, state.runtime.schedule.needsRender else { return }
        render()
    }

    func makeSnapshot() -> FrameSnapshot {
        paintedLayoutSize = layoutSize
        let display: FrameDisplayState = state.display
        let updates: [NodeID: EffectUpdate]? =
            (display.composite.isNeeded || display.composite.isNeededForPaint)
            ? nil
            : display.composite.updates
        return FrameSnapshot(
            scroll: ScrollState(
                scroll: scroll,
                interestTop: interestTop,
                interestBottom: interestBottom,
                maxScroll: maxScroll
            ),
            display: DisplaySnapshot(
                ops: display.paint.ops,
                updates: updates,
                revision: display.paint.revision,
                canvasBackground: CanvasBackground.color(of: nodes)
            ),
            preferences: ColorPreferences(
                prefersDark: tab?.prefersDark ?? false,
                usesForcedColors: tab?.forcedColors ?? false
            )
        )
    }

    func commitFrame() {
        guard let tab else { return }
        state.layout.scroll.offset = min(scroll, maxScroll)
        let snapshot: FrameSnapshot = makeSnapshot()
        state.display.composite.updates.removeAll()
        state.display.composite.isNeededForPaint = false
        browser?.commit(tab: tab, data: snapshot)
    }

    private func refreshScrollTargetRects() {
        guard let doc = document else {
            state.layout.targets.iframes.removeAll()
            state.layout.targets.blocks.removeAll()
            return
        }
        state.layout.targets.iframes = state.layout.targets.iframes.compactMap({ target in
            guard doc.contains(target.layout) else { return nil }
            return IframeTarget(
                rect: doc.absoluteBounds(target.layout),
                layout: target.layout,
                node: target.node
            )
        })
        state.layout.targets.blocks = state.layout.targets.blocks.compactMap({ target in
            guard doc.contains(target.layout) else { return nil }
            return ScrollBlockTarget(
                rect: doc.selfRect(target.layout),
                node: target.node,
                layout: target.layout
            )
        })
    }

    private func rebuildScrollTargets(_ doc: LayoutTree) {
        var iframes: [IframeTarget] = []
        var blocks: [ScrollBlockTarget] = []
        let objects: [LayoutID] = treeToList(doc, doc.rootID)
        for object in objects {
            if doc.isIframe(object) {
                iframes.append(
                    IframeTarget(
                        rect: doc.absoluteBounds(object),
                        layout: object,
                        node: doc.domID(of: object)
                    )
                )
            }
            if doc.isBlock(object),
                doc.domRef(object).style.computed.layout.overflow == .scroll
            {
                blocks.append(
                    ScrollBlockTarget(
                        rect: doc.selfRect(object),
                        node: doc.domID(of: object),
                        layout: object
                    )
                )
            }
        }
        state.layout.targets.iframes = iframes
        state.layout.targets.blocks = blocks
    }

    private func updateScrollTargets(
        _ doc: LayoutTree,
        removed: Set<LayoutID>,
        revision: UInt64
    ) -> Bool {
        let lostTarget: Bool =
            state.layout.targets.iframes.contains(where: { removed.contains($0.layout) })
            || state.layout.targets.blocks.contains(where: { removed.contains($0.layout) })
        guard lostTarget || state.layout.targets.builtRevision != revision else {
            refreshScrollTargetRects()
            return false
        }
        rebuildScrollTargets(doc)
        state.layout.targets.builtRevision = revision
        return true
    }

    // MARK: - Scroll

    @discardableResult
    func repaintForScroll() -> Bool {
        guard scrollNeedsPaint() else { return false }

        state.display.paint.isNeeded = true
        state.display.composite.isNeededForPaint = true
        CommittedGeometry.read({ paint(window: windowForScroll()) })
        commitFrame()
        return true
    }

    func scrollNeedsPaint() -> Bool {
        return !viewportFitsInPaintedWindow(margin: frameHeight)
    }

    func paintedWindowCoversViewport() -> Bool {
        return viewportFitsInPaintedWindow(margin: 0)
    }

    private func scrollTo(_ elt: DOMRef) {
        state.runtime.animation.tween = nil
        guard let doc = document else { return }
        let node: NodeID = elt.id
        let objs: [LayoutID] = treeToList(doc, doc.rootID).filter({
            doc.domID(of: $0) == node || doc.domRef($0).flatParent?.id == node
        })
        guard let obj = objs.first else { return }
        let y: CGFloat = doc.y(obj)
        if scroll < y && y + doc.height(obj) < scroll + frameHeight { return }
        state.layout.scroll.offset = max(0, min(y - Frame.scrollStep, maxScroll))
        state.layout.scroll.interestTop = max(0, scroll - frameHeight)
    }

    private func scrollToFragment(_ id: String) {
        guard let doc = document else { return }
        let target: LayoutID? = treeToList(doc, doc.rootID).first(where: {
            doc.domRef($0).element?.attributes["id"] == id
        })
        if let target = target {
            state.layout.scroll.offset = max(0, min(doc.y(target), maxScroll))
            state.runtime.animation.tween = nil
        }
    }

    func jumpTo(_ fragment: String?) {
        if let fragment {
            scrollToFragment(fragment)
        } else {
            state.layout.scroll.offset = 0
        }
        showScroll()
    }

    func restoreScroll(_ offset: CGFloat?, or fragment: String?) {
        guard let offset: CGFloat else { return jumpTo(fragment) }
        state.layout.scroll.offset = max(0, min(offset, maxScroll))
        state.runtime.animation.tween = nil
        showScroll()
    }

    private func showScroll() {
        state.layout.scroll.interestTop = max(0, scroll - frameHeight)
        browser?.applyScrollAndUpdateInterest(
            scroll: scroll,
            interestTop: interestTop,
            interestBottom: interestBottom
        )
        browser?.navigationStateChanged()
        scrollMoved()
    }

    func navigateToLocation(_ raw: String) {
        guard let base: WebURL = baseURL else { return }
        navigate(to: base.resolve(raw), replacing: false)
    }

    // HTML §7.4.2.2 "navigate": the first page of a frame is replaced, not kept as a back step.
    func navigate(to target: WebURL, replacing: Bool) {
        guard let tab, let current = url else { return }
        if replacing || (current.scheme == "about" && parentFrame != nil) {
            tab.replacePage(with: target, in: self)
        } else if target.fragment != nil, tab.isSameDocument(current, target) {
            tab.navigateToFragment(target, in: self)
        } else {
            tab.load(target, in: self)
        }
    }

    // HTML §7.2.5 "shared history push/replace state steps": an empty address keeps the
    // current one, and false stands for the SecurityError. HTML §7.4.4: the first about:blank page of
    // a frame cannot be a step of its own.
    func updateHistory(to raw: String, state: String, isPush: Bool) -> Bool {
        guard let current: WebURL = url else { return false }
        let target: WebURL? = raw.isEmpty ? WebURL(current.toString()) : URLParts.resolve(raw, base: current.toString())
        guard let target: WebURL, current.canBeRewritten(to: target) else { return false }
        tab?.updateHistory(of: self, to: target, state: state, isPush: isPush && current.scheme != "about")
        return true
    }

    func historyChanged(from old: WebURL) {
        guard js != nil, let url else { return }
        js.dispatchPopState()
        guard js != nil, old.fragment != url.fragment else { return }
        js.dispatchHashChange(from: old, to: url)
    }

    func linkURL(at x: CGFloat, y: CGFloat) -> WebURL? {
        guard let doc = document,
            let href = doc.linkHref(doc.rootID, x: x, y: y + scroll)
        else { return nil }
        return baseURL?.resolve(href)
    }

    func scrollbarCommands() -> [DisplayOp] {
        guard let doc = document else { return [] }
        guard let bar = scrollbarBarRect(
            ScrollbarGeometry(
                docHeight: doc.height(doc.rootID) + 2 * VSTEP,
                contentHeight: frameHeight,
                contentWidth: frameWidth,
                scroll: scroll
            ),
            forcedColors: tab?.forcedColors ?? false
        ) else { return [] }
        return [bar]
    }

    func scrollDown() {
        if let tween = state.runtime.animation.tween {
            tween.aim(from: scroll, by: Frame.scrollStep, within: 0...maxScroll)
        } else {
            state.runtime.animation.tween = ScrollTween(from: scroll, to: min(scroll + Frame.scrollStep, maxScroll))
        }
        requestAnimationFrame()
    }

    func scrollUp() {
        if let tween = state.runtime.animation.tween {
            tween.aim(from: scroll, by: -Frame.scrollStep, within: 0...maxScroll)
        } else {
            state.runtime.animation.tween = ScrollTween(from: scroll, to: max(scroll - Frame.scrollStep, 0))
        }
        requestAnimationFrame()
    }

    @discardableResult
    func scrollAt(x: CGFloat, y: CGFloat, deltaY: CGFloat) -> Bool {
        let adjustedY: CGFloat = y + scroll
        guard document != nil else { return false }

        if let target = state.layout.targets.iframes.last(where: {
            $0.rect.containsPoint(x, adjustedY)
        }),
            let doc = document,
            doc.contains(target.layout)
        {
            let el: ElementRef? = DOMRef(id: target.node, dom: dom).element
            if let el = el, let child = el.frame, child.loaded {
                let origin: Point = doc.absoluteContentOrigin(target.layout)
                if child.scrollAt(
                    x: x - origin.x,
                    y: adjustedY - origin.y,
                    deltaY: deltaY
                ) {
                    return true
                }
            }
        }

        // CSS Overscroll Behavior 1 §3: a scroll container that has reached its boundary passes
        // the scroll up the scroll chain, to the scroll container around it and then the viewport.
        // Targets are in tree order, so the innermost box comes last.
        for target in state.layout.targets.blocks.reversed() where target.rect.containsPoint(x, adjustedY) {
            guard let doc: LayoutTree = document,
                doc.contains(target.layout),
                let el: ElementRef = DOMRef(id: target.node, dom: dom).element
            else { continue }
            let maxScroll: CGFloat = doc.blockScrollRange(target.layout)
            let current: CGFloat = min(el.scrollOffsetY, maxScroll)
            let next: CGFloat = max(0, min(current - deltaY, maxScroll))
            guard next != current else { continue }
            el.scrollOffsetY = next
            state.runtime.interaction.scrollFocus = el.id
            setNeedsPaint()
            return true
        }

        let before: CGFloat = scroll
        scrollBy(deltaY: deltaY)
        return scroll != before
    }

    func scrollBy(deltaY: CGFloat) {
        scrollTo(offset: scroll - deltaY)
    }

    func scrollTo(offset: CGFloat) {
        state.runtime.animation.tween = nil
        state.layout.scroll.offset = max(0, min(offset, maxScroll))
        if !checkInterestRegion() {
            browser?.applyScroll(scroll)
        }
        scrollMoved()
    }

    private func scrollableAncestor(of obj: LayoutID, in doc: LayoutTree) -> NodeID? {
        var current: LayoutID? = obj
        while let c = current {
            if doc.isBlock(c),
                let el = doc.domRef(c).element,
                el.style.computed.layout.overflow == .scroll
            {
                return el.id
            }
            current = doc.parentID(of: c)
        }
        return nil
    }

    private func liveScrollBlock() -> LayoutID? {
        guard let node = state.runtime.interaction.scrollFocus, let doc = document else {
            return nil
        }
        return treeToList(doc, doc.rootID).first(where: {
            doc.isBlock($0) && doc.domID(of: $0) == node
        })
    }

    func scrollElementDown() {
        guard let node = state.runtime.interaction.scrollFocus, let doc = document,
            let block = liveScrollBlock()
        else {
            return
        }
        let maxScroll: CGFloat = doc.blockScrollRange(block)
        let current: CGFloat = min(dom.side.scrollOffsets[node] ?? 0, maxScroll)
        let next: CGFloat = min(current + Frame.scrollStep, maxScroll)
        dom.side.scrollOffsets[node] = next
        setNeedsPaint()
    }

    func scrollElementUp() {
        guard let node = state.runtime.interaction.scrollFocus, let doc = document,
            let block = liveScrollBlock()
        else { return }
        let maxScroll: CGFloat = doc.blockScrollRange(block)
        let current: CGFloat = min(dom.side.scrollOffsets[node] ?? 0, maxScroll)
        let next: CGFloat = max(current - Frame.scrollStep, 0)
        dom.side.scrollOffsets[node] = next
        setNeedsPaint()
    }

    @discardableResult
    private func checkInterestRegion() -> Bool {
        guard parentFrame == nil else {
            setNeedsPaint()
            return true
        }
        if scroll < interestTop || scroll + frameHeight > interestBottom {
            state.layout.scroll.interestTop = max(0, scroll - frameHeight)
            browser?.applyScrollAndUpdateInterest(
                scroll: scroll, interestTop: interestTop, interestBottom: interestBottom)
            return true
        }
        return false
    }

    // MARK: - Hover

    func clearHover() {
        hoversText = false
        setHoveredElements([])
        resolveCursor()
    }

    private func resolveHover() {
        guard parentFrame == nil,
            let pending = tab?.pendingHover,
            let doc = document
        else { return }
        tab?.pendingHover = nil

        browser?.measure.start("BrowserTab.hover", category: .input)
        defer { browser?.measure.stop("BrowserTab.hover") }

        let hit: LayoutHit? = doc.hitTest(doc.rootID, x: pending.x, y: pending.y + scroll)
        hoversText = hit.map({ doc.showsTextCursor(at: $0) }) ?? false
        var chain: [NodeID] = []
        var current: DOMRef? = hit.map({ DOMRef(id: $0.dom, dom: doc.dom) })
        while let node = current {
            if node.element != nil {
                chain.append(node.id)
            }
            current = node.flatParent
        }
        setHoveredElements(chain)
    }

    private func resolveCursor() {
        guard parentFrame == nil else { return }
        let declared: CursorKind = CursorKind.inherited(along: state.runtime.interaction.pointed.hovered, in: dom)
        tab?.setCursor(declared.resolved(overText: hoversText))
    }

    private func setHoveredElements(_ chain: [NodeID]) {
        setPointed(\.hovered, flag: \.isHovered, to: chain)
    }

    // Selectors 4 §9.2 and HTML §4.16.3 ":active": the ancestors match too, and so does the field of a label.
    func setActiveElement(_ node: NodeID?) {
        guard let node: NodeID else { return setPointed(\.active, flag: \.isActive, to: []) }
        let dom: DOMTree = self.dom
        let chain: [NodeID] = sequence(first: node, next: { dom.flatParent(of: $0) }).filter({ dom.isElement($0) })
        let fields: [NodeID] = chain.compactMap({ dom.tag(of: $0) == "label" ? labeledField(of: dom.ref($0))?.id : nil })
        setPointed(\.active, flag: \.isActive, to: chain + fields.filter({ !chain.contains($0) }))
    }

    private func setPointed(_ list: WritableKeyPath<PointedElements, [NodeID]>, flag: WritableKeyPath<InteractionFlags, Bool>, to chain: [NodeID]) {
        let pointed: [NodeID] = state.runtime.interaction.pointed[keyPath: list]
        let entering: Set<NodeID> = Set(chain)
        let leaving: Set<NodeID> = Set(pointed)
        guard entering != leaving else { return }

        let before: StyleSnapshot? = !pointerReachesOtherNodes ? nil : StyleSnapshotBuilder.build(root: nodes)
        var changed: [NodeID] = []
        for element in pointed where !entering.contains(element) {
            dom.setFlag(flag, false, of: element)
            changed.append(element)
        }

        for element in chain where !leaving.contains(element) {
            dom.setFlag(flag, true, of: element)
            changed.append(element)
        }
        state.runtime.interaction.pointed[keyPath: list] = chain

        for element in changed {
            noteStyleInvalidation("style.invalidate.hover.node")
            setNeedsStyle(dom.ref(element))
        }

        if let before {
            markPointedDescendants(of: changed, before: before)
        }
    }

    // MARK: - Interaction

    func keypress(_ char: String) {
        guard let f = focus, !dom.isDisabledField(f) else { return }
        let focusRef: DOMRef = dom.ref(f)
        if js.dispatchEvent(type: "keydown", el: focusRef) { return }

        if focusRef.element?.attributes["contenteditable"] != nil {
            let texts: [TextRef] = treeToList(focusRef).compactMap({ $0.text })
            let text: TextRef
            if let last = texts.last {
                text = last
            } else {
                let id: NodeID = dom.createText("")
                dom.append(id, to: f)
                text = dom.ref(id).text!
            }
            text.append(char)
            setNeedsStyle(focusRef)
        } else if dom.tag(of: f) == "input" {
            let value: String = (dom.attribute("value", of: f) ?? "") + char
            dom.setAttribute("value", value, of: f)
            setNeedsStyle(focusRef)
        } else {
            return
        }
    }

    func blur() {
        focusElement(nil)
    }

    func clearFocus() {
        guard let previous = focus else { return }
        let ref: DOMRef = dom.ref(previous)
        dom.setFlag(\.isFocused, false, of: previous)
        dom.setFlag(\.isFocusVisible, false, of: previous)
        setNeedsStyleSubtree(ref)
        _ = js?.dispatchEvent(type: "blur", el: ref)
        focus = nil
    }

    func focusElement(_ node: ElementRef?, showRing: Bool = true) {
        tab?.setFocusedFrame(self)
        if node?.id == focus { return }
        if let previous = focus {
            let ref: DOMRef = dom.ref(previous)
            dom.setFlag(\.isFocused, false, of: previous)
            dom.setFlag(\.isFocusVisible, false, of: previous)
            setNeedsStyleSubtree(ref)
            _ = js?.dispatchEvent(type: "blur", el: ref)
        }
        focus = node?.id
        if let node {
            let ref: DOMRef = node.ref
            dom.setFlag(\.isFocused, true, of: node.id)
            dom.setFlag(\.isFocusVisible, showRing, of: node.id)
            setNeedsStyleSubtree(ref)
            state.runtime.interaction.needsFocusScroll = true
            _ = js?.dispatchEvent(type: "focus", el: ref)
        }
        setNeedsLayout()
    }

    func noteScrollFocus(_ node: NodeID) {
        guard let tree: LayoutTree = document, let block: LayoutID = LayoutInvalidation.nearestBlock(dom.ref(node))?.id else { return }
        state.runtime.interaction.scrollFocus = scrollableAncestor(of: block, in: tree)
    }

    // MARK: - Text selection

    func pressText(x: CGFloat, y: CGFloat, clickCount: Int) {
        let unit: TextUnit = TextUnit(clickCount: clickCount)
        let range: TextRange? = document.flatMap({ tree in
            PageText(tree: tree).range(of: unit, atX: x, y: y + scroll)
        })
        setTextSelection(range.map({ TextSelection(anchor: $0, focus: $0, unit: unit) }))
    }

    func dragText(x: CGFloat, y: CGFloat) {
        guard var selection: TextSelection = textSelection,
            let tree: LayoutTree = document,
            let focus: TextRange = PageText(tree: tree).range(of: selection.unit, atX: x, y: y + scroll)
        else { return }
        selection.focus = focus
        setTextSelection(selection)
    }

    var selectedText: String {
        guard let selection: TextSelection = textSelection, !selection.isCollapsed,
            let tree: LayoutTree = document
        else { return "" }
        let text: PageText = PageText(tree: tree)
        guard let span: TextSpan = text.span(covering: [selection.anchor, selection.focus]) else { return "" }
        return text.string(in: span)
    }

    func selectionHighlights(in tree: LayoutTree) -> [LayoutID: [Rect]] {
        guard let selection: TextSelection = textSelection, !selection.isCollapsed else { return [:] }
        let text: PageText = PageText(tree: tree)
        guard let span: TextSpan = text.span(covering: [selection.anchor, selection.focus]) else { return [:] }
        return text.highlights(in: span)
    }

    private func setTextSelection(_ selection: TextSelection?) {
        guard selection != textSelection else { return }
        let wasShown: Bool = textSelection.map({ !$0.isCollapsed }) ?? false
        textSelection = selection
        let isShown: Bool = selection.map({ !$0.isCollapsed }) ?? false
        guard wasShown || isShown else { return }
        state.display.paint.isNeeded = true
        state.runtime.schedule.needsRender = true
        requestAnimationFrame()
    }

    // HTML §4.10.22.2 "Implicit submission"
    func enterKey() {
        guard let focus, let form: ElementRef = form(around: dom.ref(focus)) else { return }
        if let button: ElementRef = defaultButton(of: form), dom.isDisabledField(button.id) { return }
        requestSubmit(form, by: nil)
    }

    // MARK: - Invalidation

    func setNeedsRender() {
        noteStyleInvalidation("style.invalidate.render")
        StyleInvalidation.markDocument(nodes)
        state.document.sheets.pending.needsHasPrecompute = true
        invalidateStyle()
    }

    func setNeedsStyle(_ node: DOMRef) {
        noteStyleInvalidation("style.invalidate.node")
        StyleInvalidation.markNodeAndAncestors(node)
        state.document.sheets.pending.needsHasPrecompute = true
        invalidateStyle()
    }

    func setNeedsStyleSubtree(_ node: DOMRef) {
        noteStyleInvalidation("style.invalidate.subtree")
        noteStyleInvalidation("style.invalidate.subtree.nodes", by: shadowIncludingTree(node).count)
        StyleInvalidation.markSubtreeAndAncestors(node)
        state.document.sheets.pending.needsHasPrecompute = true
        invalidateStyle()
    }

    private func invalidateStyle(fromViewport: Bool = false) {
        if fromViewport {
            noteStyleInvalidation("style.invalidate.viewport")
            state.document.sheets.pending.byViewport = true
        } else {
            noteStyleInvalidation("style.invalidate.other")
            state.document.sheets.pending.byOther = true
        }
        markDocumentDirty()
        state.runtime.schedule.needsRender = true
        parentFrame?.setNeedsLayout()
        requestAnimationFrame()
    }

    private func markDocumentDirty() {
        if layoutInFlight { layoutInFlightDirty = true }
        state.layout.tree.isDirty = true
    }

    private var pointerReachesOtherNodes: Bool {
        return state.document.sheets.index.list.index.pointerStylesDescendants
            || state.document.sheets.index.shadows.trees.values.contains(where: { $0.index.pointerStylesDescendants })
    }

    private func pointerSelectors(in tree: NodeID?) -> [any CSSSelector] {
        guard let tree: NodeID else { return state.document.sheets.index.list.index.pointerAncestorSelectors }
        return state.document.sheets.index.shadows.trees[tree]?.index.pointerAncestorSelectors ?? []
    }

    private func markPointedDescendants(of changed: [NodeID], before: StyleSnapshot) {
        let after: StyleSnapshot = StyleSnapshotBuilder.build(root: nodes)
        let changedSet: Set<NodeID> = Set(changed)

        var matched: [NodeID: DOMRef] = [:]

        for element in changed {
            let ref: DOMRef = dom.ref(element)
            if let root: DOMRef = ref.shadowRoot {
                collectPointerMatches(under: root, selectors: pointerSelectors(in: root.id), snapshot: before, into: &matched)
                collectPointerMatches(under: root, selectors: pointerSelectors(in: root.id), snapshot: after, into: &matched)
            }
            guard !hasAncestor(ref, in: changedSet) else { continue }
            let selectors: [any CSSSelector] = pointerSelectors(in: dom.shadowRoot(around: element))
            collectPointerMatches(under: ref, selectors: selectors, snapshot: before, into: &matched)
            collectPointerMatches(under: ref, selectors: selectors, snapshot: after, into: &matched)
        }

        for node in matched.values {
            StyleInvalidation.markNode(node)
        }

        noteStyleInvalidation("style.invalidate.hover.matched", by: matched.count)
    }

    private func hasAncestor(_ node: DOMRef, in set: Set<NodeID>) -> Bool {
        var current: DOMRef? = node.parent
        while let ancestor = current {
            if set.contains(ancestor.id) { return true }
            current = ancestor.parent
        }
        return false
    }

    private func collectPointerMatches(
        under element: DOMRef,
        selectors: [any CSSSelector],
        snapshot: StyleSnapshot,
        into matched: inout [NodeID: DOMRef]
    ) {
        guard !selectors.isEmpty else { return }
        for child in element.children {
            guard let childElement: ElementRef = child.element,
                let index: Int = snapshot.index(of: child.id)
            else { continue }
            if selectors.contains(where: {
                subjectCanMatch($0, childElement) && $0.matches(snapshot, index)
            }) {
                matched[child.id] = child
            }
            collectPointerMatches(
                under: child,
                selectors: selectors,
                snapshot: snapshot,
                into: &matched
            )
        }
    }

    private func subjectCanMatch(_ selector: any CSSSelector, _ element: ElementRef) -> Bool {
        switch selector.key {
        case .tag(let tag):
            return element.tag == tag
        case .className(let cls):
            return element.attributes["class"]?.split(separator: " ").contains(where: { $0 == cls }) == true
        case .id(let id):
            return element.attributes["id"] == id
        case .host:
            return false
        case .universal:
            return true
        }
    }

    func addAnimation(_ animation: any Animation, to node: DOMRef) {
        let key: AnimationKey = .property(animation.animatedProperty)
        if dom.addAnimation(animation, key: key, of: node.id) {
            state.runtime.animation.activeCount += 1
        }
    }

    func setNeedsLayout() {
        state.layout.tree.forced = true
        markDocumentDirty()
        state.runtime.schedule.needsRender = true
        parentFrame?.setNeedsLayout()
        requestAnimationFrame()
    }

    func setNeedsViewportResize() {
        let mediaFlipped: Bool = !state.document.sheets.index.media.matches.isEmpty
            && !flippedMediaQueries(currentMedia()).isEmpty
        viewportGeometryPending = true
        if mediaFlipped {
            invalidateStyle(fromViewport: true)
        } else if !layoutInFlight {
            setNeedsLayout()
        }
    }

    func setNeedsPaint() {
        state.display.paint.epoch += 1
        state.display.paint.isNeeded = true
        state.runtime.schedule.needsRender = true
        parentFrame?.setNeedsPaint()
        requestAnimationFrame()
    }

    func setNeedsHoverCheck() {
        state.runtime.schedule.needsRender = true
        requestAnimationFrame()
    }

    func noteStyleInvalidation(_ name: String, by amount: Int = 1) {
        state.document.sheets.pending.counters[name, default: 0] += amount
    }

    // MARK: - Zoom

    func zoomBy(_ increment: Bool) {
        setPageZoom(pageZoom * (increment ? 1.1 : 1 / 1.1))
    }

    func resetZoom() {
        setPageZoom(1.0)
    }

    func setZoom(_ newZoom: CGFloat) {
        setPageZoom(newZoom)
    }

    func setPageZoom(_ newZoom: CGFloat) {
        guard newZoom > 0, abs(newZoom - pageZoom) > 0.001 else { return }
        pageZoom = newZoom
        viewportGeometryPending = true
        if parentFrame == nil, let tab {
            setViewport(
                width: tab.tabWidth / newZoom,
                height: tab.tabHeight / newZoom
            )
        }
        if let tab {
            for child in tab.allFrames where child.links.parent == links.id {
                child.setPageZoom(newZoom)
            }
        }
        setNeedsViewportResize()
    }

    private func emitStyleProfileCounters() {
        for (name, metric) in profiler.snapshot() where name.hasPrefix("style.") {
            guard metric.nanos > 0 || metric.count > 0 else { continue }
            browser?.measure.counter(
                name,
                ["us": Int(metric.nanos / 1_000), "count": metric.count]
            )
        }
    }

    private func currentMedia() -> MediaFeatures {
        MediaFeatures(
            preferences: ColorPreferences(
                prefersDark: tab?.prefersDark ?? false,
                usesForcedColors: tab?.forcedColors ?? false
            ),
            viewport: Size(width: frameWidth, height: frameHeight)
        )
    }

    private func flippedMediaQueries(_ media: MediaFeatures) -> Set<MediaQuery> {
        var flipped: Set<MediaQuery> = []
        for query in state.document.sheets.index.media.queries where state.document.sheets.index.media.matches[query] != media.matches(query) {
            flipped.insert(query)
        }
        return flipped
    }

    private func markRelatedNodes() {
        let rules: RelationRules = state.document.sheets.index.relations
        guard !rules.isEmpty, let before: StyleSnapshot = styleSnapshotCache, before.revision != dom.revision else { return }
        let affected: [NodeID] = rules.affected(from: before, to: cachedStyleSnapshot())
        for id: NodeID in affected { StyleInvalidation.markSubtreeAndAncestors(dom.ref(id)) }
        profiler.count("style.relations.affected", by: affected.count)
    }

    private func cachedStyleSnapshot() -> StyleSnapshot {
        guard var snapshot: StyleSnapshot = styleSnapshotCache else {
            profiler.count("style.snapshot.cacheMiss")
            let snapshot: StyleSnapshot = profiler.measure("style.snapshot.build", {
                StyleSnapshotBuilder.build(root: nodes)
            })
            styleSnapshotCache = snapshot
            return snapshot
        }
        if snapshot.revision == dom.revision {
            profiler.count("style.snapshot.cacheHit")
            return snapshot
        }
        styleSnapshotCache = nil
        profiler.measure("style.snapshot.update", {
            StyleSnapshotBuilder.update(&snapshot, dom: dom)
        })
        styleSnapshotCache = snapshot
        return snapshot
    }

    private static func selectors(of rules: [RuleIndex.Rule], in queries: Set<MediaQuery>) -> [any CSSSelector] {
        return rules.filter({ $0.0.map({ queries.contains($0) }) ?? false }).map({ $0.1 })
    }

    private func scopedStyleScope(
        _ flipped: Set<MediaQuery>
    ) -> (scope: StyleScope?, snapshot: StyleSnapshot?) {
        let selectors: [any CSSSelector] = Self.selectors(of: state.document.sheets.index.list.sorted, in: flipped)
        let shadows: [NodeID: [any CSSSelector]] = state.document.sheets.index.shadows.trees
            .mapValues({ Self.selectors(of: $0.index.orderedRules, in: flipped) })
            .filter({ !$0.value.isEmpty })
        profiler.count("style.scope.rules", by: selectors.count)
        guard !selectors.isEmpty || !shadows.isEmpty else { return (StyleScope(direct: []), nil) }

        let snapshot: StyleSnapshot = profiler.measure("style.snapshot.scope", {
            cachedStyleSnapshot()
        })
        let direct: Set<NodeID> = profiler.measure("style.scope.walk", {
            var matches: Set<NodeID> = selectors.isEmpty ? [] : ScopedStyleMatcher(selectors: selectors).directMatches(in: snapshot)
            for (root, selectors): (NodeID, [any CSSSelector]) in shadows {
                guard let index: Int = snapshot.index(of: root) else { continue }
                matches.formUnion(ScopedStyleMatcher(selectors: selectors).directMatches(under: index, in: snapshot))
            }
            for id in matches {
                StyleInvalidation.markNode(dom.ref(id))
            }
            return matches
        })
        return (StyleScope(direct: direct), snapshot)
    }

    private func recordMediaMatches(_ media: MediaFeatures) {
        state.document.sheets.index.media.matches = state.document.sheets.index.media.queries.reduce(into: [:], { verdicts, query in
            verdicts[query] = media.matches(query)
        })
    }
}

let defaultStyleSheet: [RuleIndex.Rule] = {
    guard let url = EngineResources.bundle.url(forResource: "browser", withExtension: "css"),
        let source = try? String(contentsOf: url, encoding: .utf8)
    else { return [] }
    return CSSParser(source, origin: .userAgent).parse().rules
}()
