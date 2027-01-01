import Foundation

@MainActor
public class Browser {
    public var onWillChange: (() -> Void)?
    public var tabs: [BrowserTab] = [] {
        willSet { onWillChange?() }
    }
    public var isWindowVisible: Bool = true {
        didSet {
            guard isWindowVisible != oldValue else { return }
            activeTab?.visibilityChanged()
            if !isWindowVisible { activeTab?.standIn.dismiss() }
        }
    }
    public var hasSystemFocus: Bool = true {
        didSet {
            if !hasSystemFocus { activeTab?.systemFocusLost() }
        }
    }
    public private(set) var activeTab: BrowserTab? {
        willSet { onWillChange?() }
        didSet {
            guard activeTab !== oldValue else { return }
            oldValue?.standIn.dismiss()
            frameLane.activate(activeTab?.tabID)
            oldValue?.visibilityChanged()
            activeTab?.visibilityChanged()
            showCursor(of: activeTab)
        }
    }
    public private(set) var cursor: CursorKind = .auto {
        willSet { onWillChange?() }
    }
    public var windowSize: Size = Size(width: WIDTH, height: HEIGHT) {
        didSet { frameLane.setWindow(size: windowSize) }
    }
    public var display: DisplayInfo = DisplayInfo() {
        didSet {
            frameLane.setDisplay(display)
            activeTab?.displayChanged()
        }
    }
    public var usesAsyncLayout: Bool = false
    public var drawsBesideScripts: Bool = false
    public var services: TabServices = TabServices.standard
    private var animationTimer: Timer?
    private var nextFrameTime: Date = .distantPast
    private let FRAME_BUDGET: TimeInterval = 1.0 / 60.0
    var speech: SpeechQueue = SpeechQueue(synthesizer: PlatformServices.backend.makeSpeechSynthesizer())
    public var accessibilityIsOn: Bool = false
    private var hasSpokenDocument: Bool = false
    private var announced: AnnouncedContent = AnnouncedContent()
    private var pendingHover: Point? = nil
    private var hoveredA11yNode: AccessibilityNode? = nil
    private var needsSpeakHoveredNode: Bool = false
    private var accessibilityFocusNode: AccessibilityNode? = nil
    private var scrollbarPress: ScrollbarPress? = nil
    public var isPressingScrollbar: Bool { scrollbarPress != nil }

    func beginFrame() {
        measure.setFrame(frameLane.beginFrame())
    }

    public let frameLane: FrameLane

    public var presentedFrame: PresentedFrame { frameLane.presentedFrame }

    public var canvasColor: BrowserColor {
        return frameLane.read({ $0.tabs.current.look.colors.canvas })
    }

    private var activeScrollbar: ScrollbarGeometry? { frameLane.read(\.scrollbar) }

    public var activeSidebar: (frame: Rect, color: BrowserColor)? { frameLane.read(\.sidebar) }

    private var openTabs: Set<TabID> = []
    private var needsAnimationFrame: Bool = true
    private var needsScrollPaint: Bool = false
    private var pendingScrollTarget: CGFloat? = nil
    private var resizePreview: ResizePreviewPolicy = ResizePreviewPolicy()
    private var previewPresentScheduled: Bool = false
    private var previewPresentID: UInt = 0
    private var lastPreviewPresentTime: Date = .distantPast

    public var prefersDark: Bool = false {
        willSet { onWillChange?() }
    }
    public private(set) var commitedPrefersDark: Bool = false {
        willSet { onWillChange?() }
    }

    public var forcedColors: Bool = false {
        willSet { onWillChange?() }
    }
    public private(set) var commitedForcedColors: Bool = false {
        willSet { onWillChange?() }
    }

    public let measure: MeasureTime

    public var forceFullLayout: Bool = false

    public init(tracePath: String? = nil) {
        measure = MeasureTime(path: tracePath)
        usesAsyncLayout = ProcessInfo.processInfo.environment["SAKA_ASYNC_LAYOUT"] == "1"
        drawsBesideScripts = ProcessInfo.processInfo.environment["SAKA_BESIDE_SCRIPTS"] == "1"
        frameLane = FrameLane(measure: measure)
        frameLane.reportFrames(to: { [weak self] (finished: FinishedFrame) in
            Task(operation: { @MainActor in self?.frameFinished(finished) })
        })
        measure.noteThread("main")
    }

    public var drawList: [DisplayOp] { frameLane.read({ $0.tabs.current.render.drawList }) }
    public var activeTabScroll: CGFloat { frameLane.read({ $0.tabs.current.scroll.scroll }) }
    public var contentImage: (any BrowserImage)? { frameLane.read({ $0.tabs.current.render.content.image }) }
    public var usesSublayers: Bool { frameLane.read({ $0.tabs.current.render.content.usesSublayers }) }
    public var pageZoom: CGFloat { activeTab?.link.readNow({ $0.pageZoom }) ?? 1.0 }

    public func newTab(_ url: WebURL) {
        let tab: BrowserTab = BrowserTab(
            tabHeight: windowSize.height,
            tabWidth: windowSize.width,
            services: services
        )
        tab.browser = self
        openTabs.insert(tab.tabID)
        frameLane.open(tab.tabID, zoom: 1)
        tab.standIn.reportCursor(to: { [weak tab] (kind: CursorKind) in
            Task(operation: { @MainActor in tab?.showStandInCursor(kind) })
        })
        tab.setPrefersDark(prefersDark)
        tab.setForcedColors(forcedColors)
        tab.load(url)
        activeTab = tab
        tabs.append(tab)
        frameLane.presentAgain(withNewContent: true)
        startAnimationTimer()
    }

    public func closeTab(_ tab: BrowserTab) {
        guard let index: Int = tabs.firstIndex(where: { $0 === tab }) else { return }
        tabs.remove(at: index)
        tab.browser = nil
        openTabs.remove(tab.tabID)
        frameLane.close(tab.tabID)
        tab.standIn.dismiss()
        defer { tab.close() }
        guard tab === activeTab else { return }
        guard !tabs.isEmpty else {
            activeTab = nil
            pauseAnimationTimer()
            frameLane.presentAgain(withNewContent: true)
            return
        }
        selectTab(tabs[min(index, tabs.count - 1)])
    }

    public func resize(to size: Size, deferLayout: Bool = false) {
        windowSize = size
        for tab in tabs {
            tab.resize(width: size.width, height: size.height)
        }
        guard deferLayout, activeTab != nil else {
            resizePreview.cancel()
            cancelPreviewPresent()
            return
        }
        let now: Date = Date()
        let requiresPreview: Bool = ResizePreviewPolicy.shouldPreview(
            estimatedFrameTime: frameLane.read(\.output.pace.estimate),
            frameBudget: FRAME_BUDGET,
            asyncLayout: usesAsyncLayout
        )
        resizePreview.resize(now: now, requiresPreview: requiresPreview)
        if requiresPreview {
            requestPreview(now: now)
        } else {
            cancelPreviewPresent()
        }
        if let tab: BrowserTab = activeTab {
            if usesAsyncLayout {
                tab.startPendingLayout()
            }
            setNeedsAnimationFrame(tab.tabID)
        }
    }

    private func requestPreview(now: Date) {
        let elapsed: TimeInterval = now.timeIntervalSince(lastPreviewPresentTime)
        if !previewPresentScheduled, elapsed >= FRAME_BUDGET {
            presentLatestPreview(now: now)
            return
        }
        guard !previewPresentScheduled else { return }
        previewPresentScheduled = true
        let id: UInt = previewPresentID
        let delay: TimeInterval = max(0, FRAME_BUDGET - elapsed)
        Task { @MainActor [weak self] in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
            guard let self, self.previewPresentID == id else { return }
            self.previewPresentScheduled = false
            self.presentLatestPreview(now: Date())
        }
    }

    private func presentLatestPreview(now: Date) {
        guard resizePreview.presentPreview(size: windowSize, now: now) else {
            return
        }
        lastPreviewPresentTime = now
        frameLane.presentAgain()
    }

    private func cancelPreviewPresent() {
        previewPresentID &+= 1
        previewPresentScheduled = false
    }

    public func startAnimationTimer() {
        guard animationTimer == nil else { return }
        nextFrameTime = Date()
        scheduleNextFrame()
    }

    private func scheduleNextFrame() {
        let now: Date = Date()

        nextFrameTime = max(nextFrameTime + FRAME_BUDGET, now)
        let delay: TimeInterval = nextFrameTime.timeIntervalSinceNow
        let timer: Timer = Timer(timeInterval: max(0, delay), repeats: false) {
            [weak self] _ in
            Task { @MainActor in
                self?.animationTick(at: ProcessInfo.processInfo.systemUptime)
                self?.scheduleNextFrame()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }

    public func stopAnimationTimer() {
        pauseAnimationTimer()
        resizePreview.cancel()
        measure.close()
    }

    public func pauseAnimationTimer() {
        animationTimer?.invalidate()
        animationTimer = nil
    }

    private func animationTick(at time: TimeInterval? = nil) {
        notePageAnswers()
        guard needsAnimationFrame else {
            return
        }
        if !frameLane.read(\.work.isInFlight), flushScrollPaint() {
            return
        }
        let now: Date = Date()
        let allowsDuringPreview: Bool = ResizePreviewPolicy.allowsLayoutDuringPreview(
            asyncLayout: usesAsyncLayout
        )
        if resizePreview.presentPreview(size: windowSize, now: now) {
            cancelPreviewPresent()
            frameLane.presentAgain()
            if !allowsDuringPreview {
                return
            }
        }
        if !allowsDuringPreview {
            guard resizePreview.allowsLayout(now: now) else {
                return
            }
        }
        cancelPreviewPresent()
        needsAnimationFrame = false
        frameLane.beginPageFrame()
        activeTab?.runAnimationFrame(at: time)
    }

    public func advanceFrame(at time: TimeInterval? = nil) {
        animationTick(at: time)
    }

    public func notePageAnswers() {
        activeTab?.standIn.noteAnswer()
    }

    public var isRenderIdle: Bool {
        let layoutInFlight: Bool = activeTab?.link.readNow({ $0.allFrames.contains(where: { $0.isLayoutInFlight }) }) ?? false
        return frameLane.isIdle && !layoutInFlight
    }

    func commit(tab: TabID, data: FrameSnapshot) {
        guard tab == activeTab?.tabID else { return }
        if frameLane.read({ $0.tabs.current.display.revisions.paint }) != data.display.revision { onWillChange?() }
        updateAccessibilityBounds()
        frameLane.commit(data, of: tab)
    }

    func commitEffects(_ effects: [NodeKey: EffectUpdate], of tab: TabID) {
        frameLane.commitEffects(effects, of: tab)
    }

    private func frameFinished(_ finished: FinishedFrame) {
        defer { frameLane.noteReportRead() }
        if finished.tab == activeTab?.tabID {
            if commitedPrefersDark != finished.preferences.prefersDark { commitedPrefersDark = finished.preferences.prefersDark }
            if commitedForcedColors != finished.preferences.usesForcedColors { commitedForcedColors = finished.preferences.usesForcedColors }
        }
        updateAccessibility()
        if !frameLane.read(\.work.isInFlight) { scheduleScrollPaint() }
    }

    private func updateAccessibilityBounds() {
        resolvePendingHover()
        frameLane.setAccessibility(AccessibilityBounds(
            hoveredBounds: hoveredA11yNode?.absoluteBounds(),
            readBounds: accessibilityFocusNode?.absoluteBounds()
        ))
    }

    private func resolvePendingHover() {
        guard let pending = pendingHover else { return }
        let adjustedY: CGFloat = pending.y / pageZoom + activeTabScroll
        if let hit = activeTab?.link.readNow({ $0.accessibilityTree })?.hitTest(x: pending.x / pageZoom, y: adjustedY) {
            if hoveredA11yNode == nil || hit.node.key != hoveredA11yNode!.node.key {
                needsSpeakHoveredNode = true
            }
            hoveredA11yNode = hit
        }
        pendingHover = nil
    }

    func tabUpdated(_ envelope: TabUpdateEnvelope, of tab: BrowserTab) {
        guard openTabs.contains(tab.tabID) else { return }
        if case .keyAnswer = envelope.update {
        } else {
            onWillChange?()
        }
        tab.apply(envelope.update)
        if case .cursor = envelope.update { tabCursorChanged(tab) }
    }

    func setNeedsAnimationFrame(_ tab: TabID) {
        if tab == activeTab?.tabID {
            needsAnimationFrame = true
        }
    }

    public func applyScroll(_ scroll: CGFloat) {
        guard showsScrollBeforeRepaint(scroll) else {
            scheduleScrollPaint()
            return
        }
        updateAccessibilityBounds()
        frameLane.scroll(to: scroll)
        scheduleScrollPaint()
    }

    public func applyScrollAndUpdateInterest(scroll: CGFloat, interestTop: CGFloat, interestBottom: CGFloat) {
        guard showsScrollBeforeRepaint(scroll) else {
            scheduleScrollPaint()
            return
        }
        updateAccessibilityBounds()
        frameLane.scroll(to: scroll, interestTop: interestTop, interestBottom: interestBottom)
    }

    private func showsScrollBeforeRepaint(_ scroll: CGFloat) -> Bool {
        guard let frame: Frame = activeTab?.link.readNow({ $0.rootFrame }), frame.scrollNeedsPaint() else {
            needsScrollPaint = false
            pendingScrollTarget = nil
            return true
        }
        pendingScrollTarget = scroll
        needsScrollPaint = true
        needsAnimationFrame = true
        return frame.paintedWindowCoversViewport()
    }

    private func scheduleScrollPaint() {
        guard needsScrollPaint else { return }
        Task { @MainActor [weak self] in
            self?.flushScrollPaint()
        }
    }

    @discardableResult
    private func flushScrollPaint() -> Bool {
        guard needsScrollPaint else { return false }
        needsScrollPaint = false
        let target: CGFloat = pendingScrollTarget ?? activeTab?.link.readNow({ $0.rootFrame.scroll }) ?? 0
        pendingScrollTarget = nil
        if activeTab?.link.readNow({ $0.rootFrame.repaintForScroll() }) ?? false {
            return true
        }
        frameLane.presentScrolled(to: target)
        return false
    }

    public func togglePrefersDark() {
        prefersDark = !prefersDark
        activeTab?.setPrefersDark(prefersDark)
    }

    public func toggleForcedColors() {
        forcedColors = !forcedColors
        activeTab?.setForcedColors(forcedColors)
    }

    // MARK: - Scroll

    public func pressScrollbar(x: CGFloat, y: CGFloat) -> Bool {
        scrollbarPress = nil
        guard let geometry: ScrollbarGeometry = activeScrollbar, let tab: BrowserTab = activeTab else { return false }
        if geometry.thumbGrabContains(x: x, y: y), let thumb: Rect = geometry.thumbRect {
            scrollbarPress = .thumb(grabOffset: y - thumb.top)
            return true
        }
        guard let pageDelta: CGFloat = geometry.trackPageDelta(x: x, y: y) else { return false }
        scrollbarPress = .track
        tab.scrollBy(deltaY: -pageDelta)
        return true
    }

    public func dragScrollbar(y: CGFloat) {
        guard case .thumb(let grabOffset)? = scrollbarPress,
            let geometry: ScrollbarGeometry = activeScrollbar,
            let tab: BrowserTab = activeTab
        else { return }
        tab.scrollTo(offset: geometry.scroll(forThumbTop: y - grabOffset))
    }

    public func releaseScrollbar() {
        scrollbarPress = nil
    }

    // MARK: - Zoom

    public func incrementZoom(_ increment: Bool) {
        activeTab?.zoomBy(increment)
    }

    public func resetZoom() {
        activeTab?.resetZoom()
    }

    public func setZoom(_ newZoom: CGFloat) {
        activeTab?.setZoom(newZoom)
    }

    public func cycleTabs() {
        guard !tabs.isEmpty, let current = activeTab,
            let idx = tabs.firstIndex(where: { $0 === current })
        else {
            return
        }
        let nextIdx: Int = (idx + 1) % tabs.count
        selectTab(tabs[nextIdx])
    }

    public func selectTab(_ tab: BrowserTab) {
        guard tab !== activeTab else { return }
        activeTab?.clearHover()
        activeTab = tab
        hoveredA11yNode = nil
        hasSpokenDocument = false
        announced = AnnouncedContent()
        frameLane.needFirstFrame()
        needsAnimationFrame = true
        activeTab?.runAnimationFrame()
        frameLane.presentAgain(withNewContent: true)
    }

    private func speakText(_ text: String) {
        speech.speak(text)
    }

    private func speakDocument() {
        guard let tree = activeTab?.link.readNow({ $0.accessibilityTree }) else { return }
        var text: String = "Here the document contents: "
        for node in treeToList(tree) {
            if !node.text.isEmpty { text += "\n" + node.text }
        }
        speech.stop()
        speakText(text)
    }

    public func advanceAccessibility() {
        guard accessibilityIsOn, let tree = activeTab?.link.readNow({ $0.accessibilityTree }) else { return }
        let readable: [AccessibilityNode] = treeToList(tree).filter({ !$0.text.isEmpty })
        guard !readable.isEmpty else { return }

        var nextIndex: Int = 0
        if let current = accessibilityFocusNode, let idx = readable.firstIndex(where: { $0.node.key == current.node.key }) {
            nextIndex = idx + 1
        }

        if nextIndex < readable.count {
            let next: AccessibilityNode = readable[nextIndex]
            accessibilityFocusNode = next
            speakNode(next, "")
        } else {
            accessibilityFocusNode = nil
            speakText("End of document")
        }

        updateAccessibilityBounds()
        frameLane.drawAgain()
    }

    func forgetSpoken(_ freed: [NodeID], in dom: DOMTree) {
        announced.forget(freed, of: dom.id)
    }

    private func speakNode(_ node: AccessibilityNode, _ prefix: String) {
        let text: String = prefix + node.text
        if !text.isEmpty { speakText(text) }
    }

    func updateAccessibility() {
        guard accessibilityIsOn, let tab: BrowserTab = activeTab, let tree: AccessibilityNode = tab.link.readNow({ $0.accessibilityTree }) else { return }

        if !hasSpokenDocument {
            speakDocument()
            hasSpokenDocument = true
        }

        let allNodes: [AccessibilityNode] = treeToList(tree)
        announced.keepOnly(Set(tab.link.readNow({ $0.allFrames.map(\.dom.id) }) + allNodes.map(\.node.dom.id)))

        let liveNodes: [AccessibilityNode] = allNodes.filter({ $0.live != "off" && $0.role != "alert" })
        for node in liveNodes {
            let key: NodeKey = node.node.key
            let newText: String = node.announcement
            guard let oldText = announced.liveTexts[key] else {
                announced.liveTexts[key] = newText
                continue
            }
            if newText != oldText {
                announced.liveTexts[key] = newText
                if !newText.isEmpty {
                    if node.live == "assertive" {
                        speech.speakUrgent(newText)
                    } else {
                        speech.speakPolite(newText)
                    }
                }
            }
        }

        var alerts: [NodeKey: String] = [:]
        for alert: AccessibilityNode in allNodes where alert.role == "alert" {
            let text: String = alert.announcement
            if !text.isEmpty, text != announced.alerts[alert.node.key] { speakText("New alert " + text) }
            alerts[alert.node.key] = text
        }
        announced.alerts = alerts

        let currentFocus: NodeKey? = tab.link.readNow({ $0.focus?.ref.key })
        if currentFocus != announced.focus {
            if let currentFocus: NodeKey,
                let focused = allNodes.first(where: { $0.node.key == currentFocus })
            {
                speakNode(focused, "element focused ")
            }
            announced.focus = currentFocus
        }

        if needsSpeakHoveredNode, let hovered = hoveredA11yNode {
            speech.stop()
            speakNode(hovered, "Hit test ")
        }

        needsSpeakHoveredNode = false
    }

    public func toggleAccessibility() {
        accessibilityIsOn = !accessibilityIsOn
        if accessibilityIsOn { hasSpokenDocument = false }
        activeTab?.needAccessibility()
        hoveredA11yNode = nil
        accessibilityFocusNode = nil
        needsSpeakHoveredNode = false
    }

    public func handleHover(_ input: MouseInput) {
        activeTab?.move(input)
        guard accessibilityIsOn, activeTab?.link.readNow({ $0.accessibilityTree }) != nil else { return }
        pendingHover = input.position
        updateAccessibilityBounds()
        frameLane.drawAgain()
    }

    func tabCursorChanged(_ tab: BrowserTab) {
        guard tab === activeTab else { return }
        showCursor(of: tab)
    }

    private func showCursor(of tab: BrowserTab?) {
        let kind: CursorKind = tab?.cursor ?? .auto
        guard kind != cursor else { return }
        cursor = kind
    }
}

// MARK: - ScrollbarPress

private enum ScrollbarPress {
    case thumb(grabOffset: CGFloat)
    case track
}
