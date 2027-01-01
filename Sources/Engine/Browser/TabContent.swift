import Foundation

@MainActor
final class TabContent: Identifiable, PageHost {
    private(set) var didYouMean: WebURL? = nil
    private var isSelectingText: Bool = false
    private var navigationSequence: UInt64 = 0

    private nonisolated(unsafe) var visitedURL: Set<String> = []
    var hasVisitedURLs: Bool { !visitedURL.isEmpty }
    var history: SessionHistory = SessionHistory()

    private var nextFrameID: Int = 0
    private var framesByID: [FrameID: Frame] = [:]
    private(set) var rootFrameID: FrameID!
    private(set) var focusedFrameID: FrameID!

    var rootFrame: Frame { framesByID[rootFrameID]! }
    var focusedFrame: Frame { framesByID[focusedFrameID]! }
    var allFrames: [Frame] { Array(framesByID.values) }

    private(set) var tabHeight: CGFloat
    private(set) var tabWidth: CGFloat

    var pageZoom: CGFloat { rootFrame.pageZoom }

    let sessionStorage: SessionStorage = SessionStorage()
    private(set) var taskRunner: TaskRunner = TaskRunner()
    let renderLane: RenderLane = RenderLane()
    let timers: PageTimers = PageTimers()
    private(set) lazy var standIn: StandIn = StandIn(for: laneID, on: renderLane)
    let styleTable: StyleTable = StyleTable()
    let fieldPattern: FieldPattern = FieldPattern()
    let services: TabServices
    private let ownLane: FrameLane?
    private let ownMeasure: MeasureTime?
    var lane: FrameLane? { ownLane ?? browser?.frameLane }
    var measure: MeasureTime? { ownMeasure ?? browser?.measure }
    var scrollPaint: ScrollPaintState = ScrollPaintState()
    let messagePorts: MessagePortStore = MessagePortStore()
    let workers: WorkerStore = WorkerStore()
    private var madeScriptGroup: (any ScriptGroup)? = nil

    var scriptGroup: any ScriptGroup {
        if let madeScriptGroup { return madeScriptGroup }
        let group: any ScriptGroup = PlatformServices.backend.makeScriptGroup()
        madeScriptGroup = group
        return group
    }
    weak var browser: Browser?
    var settings: TabSettings? = nil
    var emit: (@Sendable (TabUpdate) -> Void)? = nil
    var lastFacts: TabFacts? = nil

    var prefersDark: Bool = false {
        didSet {
            if oldValue != prefersDark { rootFrame.setNeedsRender() }
        }
    }

    var forcedColors: Bool = false {
        didSet {
            if oldValue != forcedColors { rootFrame.setNeedsRender() }
        }
    }

    var url: WebURL! { rootFrame.url }
    var nodes: DOMRef { rootFrame.nodes }
    var document: LayoutTree? { rootFrame.document }
    var displayList: [DisplayOp] { rootFrame.displayList }
    var title: String { rootFrame.title }
    var isSecure: Bool { rootFrame.isSecure }
    var isNotSecure: Bool { rootFrame.url?.scheme == "http" }
    var isLoaded: Bool { rootFrame.loaded }
    var isLoading: Bool { pendingLoads > 0 }
    private var pendingLoads: Int = 0
    var focus: ElementRef? {
        guard let focused = focusedFrame.focus else { return nil }
        return focusedFrame.dom.ref(focused).element
    }
    var pendingHover: Point? = nil
    var pointer: PointerState = PointerState()
    var pressedByKey: PointerTarget?
    var cursor: CursorKind = .auto
    let laneID: TabID = TabID()
    private(set) var frameTime: TimeInterval = 0
    private var handover: (started: [StandInStart], time: TimeInterval) = ([], 0)
    private static let handoverTime: TimeInterval = 0.5
    var needsAccessibility: Bool = false

    init(
        tabHeight: CGFloat, tabWidth: CGFloat, services: TabServices = TabServices.standard, lane: FrameLane? = nil, measure: MeasureTime? = nil
    ) {
        self.services = services
        self.ownLane = lane
        self.ownMeasure = measure
        self.tabHeight = tabHeight
        self.tabWidth = tabWidth
        let frame: Frame = Frame(
            tab: self,
            parentID: nil,
            element: nil,
            frameWidth: tabWidth,
            frameHeight: tabHeight
        )
        taskRunner.host = self
        rootFrameID = frame.links.id
        focusedFrameID = frame.links.id
    }

    func markVisited(_ url: String) {
        visitedURL.insert(url)
    }

    func hasVisited(_ url: String) -> Bool {
        visitedURL.contains(url)
    }

    func reserveFrameID() -> FrameID {
        let id: FrameID = FrameID(raw: nextFrameID)
        nextFrameID += 1
        return id
    }

    func registerFrame(_ frame: Frame) {
        framesByID[frame.links.id] = frame
    }

    func removeFrame(_ id: FrameID) {
        framesByID.removeValue(forKey: id)
    }

    func frame(_ id: FrameID?) -> Frame? {
        guard let id else { return nil }
        return framesByID[id]
    }

    func load(_ url: WebURL, payload: String? = nil) {
        load(url, payload: payload, in: rootFrame, by: .user)
    }

    func load(_ url: WebURL, payload: String? = nil, in frame: Frame, by source: NavigationSource) {
        beginNavigation(to: url, payload: payload, in: frame, by: source)
        frame.load(url, source.request(payload: payload))
    }

    func open(_ address: TypedAddress) {
        beginNavigation(to: address.url, payload: nil, in: rootFrame, by: .user)
        rootFrame.load(address.url, .get(by: .user), fallback: address.fallback)
        if let alternate: WebURL = address.alternate {
            offerIfItExists(alternate)
        }
    }

    func dismissDidYouMean() {
        didYouMean = nil
        publishFacts()
    }

    private func offerIfItExists(_ alternate: WebURL) {
        let sequence: UInt64 = navigationSequence
        let hostExists: TabServices.HostCheck = services.hostExists
        _ = fetch({ await hostExists(alternate.host) }, then: { [weak self] (exists: Bool) -> Void in
            guard exists, let self, self.navigationSequence == sequence else { return }
            self.didYouMean = alternate
            self.publishFacts()
        })
    }

    func startTopLevelNavigation() {
        navigationSequence &+= 1
        didYouMean = nil
    }

    // HTML §7.4.2.2 "navigate" with history handling "replace"
    func replacePage(with url: WebURL, in frame: Frame, by source: NavigationSource) {
        if let old: WebURL = frame.url, isSameDocument(old, url), url.fragment != nil {
            return navigateToFragment(url, in: frame, replacing: true)
        }
        history.beginReplacing(frame.links.id, with: url, by: source)
        if frame === rootFrame { startTopLevelNavigation() }
        frame.load(url, source.request())
        publishFacts()
    }

    private func beginNavigation(to url: WebURL, payload: String?, in frame: Frame, by source: NavigationSource) {
        history.change(frame.links.id, { $0.scroll = frame.scroll })
        history.begin(frame.links.id, at: url, payload: payload, by: source)
        if frame === rootFrame {
            startTopLevelNavigation()
        }
        publishFacts()
    }

    func isSameDocument(_ a: WebURL, _ b: WebURL) -> Bool {
        return a.scheme == b.scheme
            && a.host == b.host
            && a.port == b.port
            && a.path == b.path
    }

    nonisolated static func isExecutableScript(
        status: Int,
        headers: [String: String],
        url: WebURL
    ) -> Bool {
        guard status == 200 else {
            print("Refused execute script from", url.toString(), "- server replied", status)
            return false
        }
        guard let contentType = headers["content-type"] else { return true }
        guard MIMEType.isJavaScript(contentType) else {
            print(
                "Refused to execute script from", url.toString(),
                "because it's MIME type (\(MIMEType.essence(contentType))) is not executable"
            )
            return false
        }
        return true
    }

    nonisolated static func isUsableStylesheet(
        status: Int,
        headers: [String: String],
        url: WebURL
    ) -> Bool {
        guard status == 200 else {
            print("Refused to apply stylesheet from", url.toString(), "- server replied", status)
            return false
        }
        guard let contentType = headers["content-type"] else { return true }
        guard MIMEType.isCSS(contentType) else {
            print(
                "Refused to apply stylesheet from", url.toString(),
                "because it's MIME type (\(MIMEType.essence(contentType))) is not text/css"
            )
            return false
        }
        return true
    }

    func beginFrame(at time: TimeInterval? = nil) {
        frameTime = time ?? frameTime + secondsPerFrame
    }

    func runAnimationFrame(at time: TimeInterval? = nil) {
        beginFrame(at: time)
        takeOverFromStandIn()
        measure?.setFrame(lane?.beginFrame() ?? 0)
        deliverPointerMove()
        let frames: [Frame] = allFrames.sorted(by: { $0.windowID < $1.windowID })
        for frame in frames where frame.loaded {
            inlineCacheProbe(frame, "tab-before-frame-\(frame.links.id)")
            frame.runAnimationFrame()
            inlineCacheProbe(frame, "tab-after-frame-\(frame.links.id)")
        }
        if needsAccessibility, settings?.accessibilityIsOn == true {
            measure?.start("BrowserTab.a11y")
            let tree: AccessibilityNode = AccessibilityNode(node: rootFrame.nodes)
            tree.build()
            let documents: Set<DocumentID> = Set(allFrames.map(\.dom.id) + treeToList(tree).map(\.node.dom.id))
            emit?(.accessibility(AccessibilityTree(tree, focus: focus?.ref.key, documents: documents)))
            measure?.stop("BrowserTab.a11y")
            needsAccessibility = false
        }
        paintAndCommit(frames)
    }

    func paintAndCommit() {
        paintAndCommit(allFrames.sorted(by: { $0.windowID < $1.windowID }))
    }

    func startPendingLayout() {
        for frame in allFrames.sorted(by: { $0.windowID < $1.windowID }) where frame.loaded {
            frame.startPendingLayout()
        }
    }

    var watchesLayout: Bool { framesByID.values.contains(where: { $0.js?.watchesLayout == true }) }

    // HTML §8.1.7.3 "update the rendering": observers see the finished layout before it is painted.
    private func updateLayoutObservers(_ frames: [Frame]) {
        guard watchesLayout, !frames.contains(where: { $0.isLayoutInFlight }) else { return }
        let watching: [Frame] = frames.filter({ $0.loaded && $0.js?.watchesLayout == true })
        for frame: Frame in watching { frame.js.updateResizeObservers() }
        for frame: Frame in frames where frame.loaded { frame.settleLayout() }
        for frame: Frame in watching { frame.js?.updateIntersectionObservers() }
    }

    private func paintAndCommit(_ frames: [Frame]) {
        updateLayoutObservers(frames)
        show(frames)
    }

    func showInstalledLayout() {
        show(allFrames.sorted(by: { $0.windowID < $1.windowID }))
    }

    private func show(_ frames: [Frame]) {
        let hasPass: Bool = frames.contains(where: { $0.isLayoutInFlight })
        if hasPass {
            let installedTreesAreCurrent: Bool = !frames.contains(where: { $0.layoutBlocksPaint })
            guard installedTreesAreCurrent, rootFrame.needsPaint else { return commitEffects(of: frames) }
        }
        inlineCacheProbe(rootFrame, "tab-before-paint")
        CommittedGeometry.read({ rootFrame.paint() }, when: hasPass)
        inlineCacheProbe(rootFrame, "tab-after-paint")
        for frame in frames {
            frame.clearPaintRequest()
        }
        inlineCacheProbe(rootFrame, "tab-before-commit")
        rootFrame.commitFrame()
        inlineCacheProbe(rootFrame, "tab-after-commit")
    }

    private func takeOverFromStandIn() {
        let report: StandInReport = standIn.takeReport()
        if report.hovered {
            handover = (report.started, frameTime)
            rootFrame.takeOverHover()
        }
    }

    func takeStandInStart(of node: NodeKey, _ key: AnimationKey) -> StyleAnimation? {
        guard continuesStandIn else { return nil }
        guard let index: Int = handover.started.lastIndex(where: { $0.node == node && $0.key == key }) else { return nil }
        return handover.started.remove(at: index).animation
    }

    var standInStartCount: Int { handover.started.count }

    var continuesStandIn: Bool {
        return !handover.started.isEmpty && frameTime - handover.time < Self.handoverTime
    }

    var shownTime: TimeInterval {
        return allFrames.compactMap({ $0.layoutAnimationTime }).min() ?? frameTime
    }

    func handToStandIn(_ data: FrameSnapshot, window: PaintWindow) {
        guard settings?.layout.drawsBesideScripts == true, isActive, let lane else { return }
        let frames: [Frame] = allFrames.filter({ $0.loaded || $0 === rootFrame })
        guard !frames.contains(where: { $0.isLayoutInFlight }) else { return }
        var given: [FrameID: StandInFrame] = [:]
        for frame: Frame in frames { given[frame.links.id] = frame.standInFrame() }
        standIn.take(StandInPicture(root: rootFrameID, frames: given, shown: data, window: window), to: lane)
    }

    private func commitEffects(of frames: [Frame]) {
        let effects: [NodeKey: EffectUpdate] = frames.reduce(into: [:], { (all: inout [NodeKey: EffectUpdate], frame: Frame) in
            all.merge(frame.takeEffects(), uniquingKeysWith: { (_: EffectUpdate, new: EffectUpdate) -> EffectUpdate in new })
        })
        if !effects.isEmpty { lane?.commitEffects(effects, of: laneID) }
    }

    func linkURL(at x: CGFloat, y: CGFloat) -> WebURL? {
        let zoom: CGFloat = rootFrame.pageZoom
        return rootFrame.linkURL(at: x / zoom, y: y / zoom)
    }

    func scrollbarCommands() -> [DisplayOp] {
        rootFrame.scrollbarCommands()
    }

    func resize(width: CGFloat, height: CGFloat) {
        let widthChanged: Bool = width != tabWidth
        let heightChanged: Bool = height != tabHeight
        guard widthChanged || heightChanged else { return }
        tabWidth = width
        tabHeight = height
        measure?.counter(
            "BrowserTab.resize",
            [
                "width": Int(width),
                "height": Int(height),
                "widthChanged": widthChanged ? 1 : 0,
                "heightChanged": heightChanged ? 1 : 0,
            ]
        )
        rootFrame.setViewport(
            width: width / rootFrame.pageZoom,
            height: height / rootFrame.pageZoom
        )
        rootFrame.setNeedsViewportResize()
    }

    func scrollAt(x: CGFloat, y: CGFloat, deltaY: CGFloat) {
        measure?.span("BrowserTab.scrollAt", category: .input) {
            let zoom: CGFloat = rootFrame.pageZoom
            rootFrame.scrollAt(x: x / zoom, y: y / zoom, deltaY: deltaY / zoom)
        }
    }

    func scrollBy(deltaY: CGFloat) {
        measure?.span("BrowserTab.scrollBy", category: .input) {
            rootFrame.scrollBy(deltaY: deltaY / rootFrame.pageZoom)
        }
    }

    func scrollTo(offset: CGFloat) {
        measure?.span("BrowserTab.scrollTo", category: .input) {
            rootFrame.scrollTo(offset: offset / rootFrame.pageZoom)
        }
    }

    func reload() {
        reload(rootFrame)
    }

    func reload(_ frame: Frame) {
        if history.entry(of: frame.links.id) == nil, frame.url != nil { pageShown(in: frame) }
        guard let entry: SessionHistoryEntry = history.entry(of: frame.links.id) else { return }
        guard entry.payload == nil || confirmsResubmit() else { return }
        history.beginAgain(frame.links.id, entry)
        frame.load(entry.url, entry.source.request(payload: entry.payload), kind: .reload)
    }

    func confirmsResubmit() -> Bool {
        return services.showConfirm("Resubmit form?", "This page was loaded by submitting a form. Do you want to resubmit it?")
    }

    func blur() {
        focusedFrame.blur()
    }

    func focusElement(_ node: ElementRef?, showRing: Bool = true) {
        focusedFrame.focusElement(node, showRing: showRing)
    }

    func setFocusedFrame(_ frame: Frame) {
        guard focusedFrameID != frame.links.id else { return }
        let previous: Frame? = framesByID[focusedFrameID]
        focusedFrameID = frame.links.id
        previous?.clearFocus()
    }

    func loadStarted() {
        pendingLoads += 1
        publishLoading()
    }

    func loadEnded() {
        pendingLoads -= 1
        publishLoading()
    }

    // HTML §9.3.3 "window post message steps": the message is for the page that is open now, and its
    // origin is compared in the task that delivers it.
    func postMessage(_ message: WindowMessage, to windowID: Int, targetOrigin: String) {
        guard let target: Frame = framesByID[FrameID(raw: windowID)], let runtime: JSRuntime = target.js else {
            messagePorts.close(message.ports)
            return
        }
        let ports: MessagePortStore = messagePorts
        let task: BrowserTask = BrowserTask(name: "postMessage", priority: .low, measure: measure) {
            guard target.js === runtime, runtime.isAttached, message.isMeant(for: target.origin, targetOrigin: targetOrigin) else {
                ports.close(message.ports)
                return
            }
            ports.receive(message.ports, by: runtime)
            runtime.dispatchMessage(message)
        }
        taskRunner.scheduleTask(task)
    }

    // HTML §6.6.5: without a focus, the way back starts at the end.
    @discardableResult
    func advanceTab(isBackward: Bool = false) -> Bool {
        let targets: [FocusTarget] = focusOrder(of: rootFrame)
        let isInFrame: (FocusTarget) -> Bool = { [focusedFrameID] (target: FocusTarget) -> Bool in target.frame == focusedFrameID }
        let focused: Int? = focusedFrame.focus.flatMap({ (id: NodeID) -> Int? in targets.firstIndex(where: { isInFrame($0) && $0.element == id }) })
        let next: Int
        if let focused {
            next = focused + (isBackward ? -1 : 1)
        } else if isBackward {
            next = (focusedFrameID == rootFrameID ? nil : targets.lastIndex(where: isInFrame)) ?? targets.count - 1
        } else {
            next = targets.firstIndex(where: isInFrame) ?? 0
        }
        guard targets.indices.contains(next) else {
            focusedFrame.focusElement(nil)
            return false
        }
        let target: FocusTarget = targets[next]
        guard let frame: Frame = framesByID[target.frame],
            let element: ElementRef = frame.dom.ref(target.element).element
        else {
            return false
        }
        frame.focusElement(element)
        return true
    }

    func pressText(x: CGFloat, y: CGFloat, clickCount: Int) {
        let zoom: CGFloat = rootFrame.pageZoom
        rootFrame.pressText(x: x / zoom, y: y / zoom, clickCount: clickCount)
        isSelectingText = true
    }

    func dragText(x: CGFloat, y: CGFloat) {
        guard isSelectingText else { return }
        let zoom: CGFloat = rootFrame.pageZoom
        rootFrame.dragText(x: x / zoom, y: y / zoom)
    }

    func releaseText() {
        isSelectingText = false
    }

    var selectedText: String { rootFrame.selectedText }

    func hover(x: CGFloat, y: CGFloat) {
        let zoom: CGFloat = rootFrame.pageZoom
        standIn.point(at: Point(x: x / zoom, y: y / zoom))
        pendingHover = Point(x: x / zoom, y: y / zoom)
        rootFrame.setNeedsHoverCheck()
    }

    func clearHover() {
        pendingHover = nil
        standIn.point(at: nil)
        leavePage()
        rootFrame.clearHover()
    }

    func setCursor(_ kind: CursorKind) {
        guard kind != cursor else { return }
        cursor = kind
        emit?(.cursor(kind))
    }

    var isOpen: Bool { settings != nil }
    var isActive: Bool { settings?.isActive == true }
    var usesAsyncLayout: Bool { settings?.layout.usesAsyncLayout == true }
    var forcesFullLayout: Bool { settings?.layout.forcesFullLayout == true }
    var display: DisplayInfo { settings?.window.display ?? DisplayInfo() }

    // HTML §6.2 "Page visibility"
    var isVisible: Bool { settings?.isVisible == true }

    // HTML §6.6.4 "has focus steps"
    func hasFocus(_ frame: Frame) -> Bool {
        guard settings?.hasFocus == true else { return false }
        var current: Frame? = focusedFrame
        while let candidate: Frame = current {
            if candidate === frame { return true }
            current = candidate.parentFrame
        }
        return false
    }

    // Screen Orientation §8.4: a page hears of the change before the frames in it.
    func displayChanged() {
        var pending: [Frame] = [rootFrame]
        while let frame: Frame = pending.popLast() {
            frame.js?.updateScreenOrientation()
            pending += allFrames.filter({ $0.links.parent == frame.links.id })
        }
    }

    func visibilityChanged() {
        for frame: Frame in allFrames where frame.js != nil {
            frame.js.dispatchVisibilityChange()
        }
    }

    func zoomBy(_ increment: Bool) {
        rootFrame.zoomBy(increment)
    }

    func resetZoom() {
        rootFrame.resetZoom()
    }

    func setZoom(_ newZoom: CGFloat) {
        rootFrame.setZoom(newZoom)
    }
}
