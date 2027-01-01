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
        }
    }
    public var hasSystemFocus: Bool = true {
        didSet {
            if !hasSystemFocus { activeTab?.pressedByKey = nil }
        }
    }
    public private(set) var activeTab: BrowserTab? {
        willSet { onWillChange?() }
        didSet {
            guard activeTab !== oldValue else { return }
            oldValue?.visibilityChanged()
            activeTab?.visibilityChanged()
            showCursor(of: activeTab)
        }
    }
    public private(set) var cursor: CursorKind = .auto {
        willSet { onWillChange?() }
    }
    public var windowSize: Size = Size(width: WIDTH, height: HEIGHT)
    public var display: DisplayInfo = DisplayInfo() {
        didSet { activeTab?.displayChanged() }
    }
    public var usesAsyncLayout: Bool = false
    private var animationTimer: Timer?
    private var nextFrameTime: Date = .distantPast
    private let FRAME_BUDGET: TimeInterval = 1.0 / 60.0
    private var frameStartTime: Date = .distantPast
    private var recentFrameTimes: [TimeInterval] = []
    private let frameHistorySize: Int = 5
    private var estimatedFrameTime: TimeInterval = 1.0 / 60.0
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

    private var activePresentation: TabPresentation {
        get { activeTab?.presentation ?? TabPresentation.empty }
        set { activeTab?.presentation = newValue }
    }
    private var presentSequence: Int = 0
    private var contentRevision: Int = 0

    public var drawList: [DisplayOp] { activePresentation.render.drawList }
    public var activeTabScroll: CGFloat { activePresentation.scroll.scroll }
    public var pageZoom: CGFloat { activeTab?.pageZoom ?? 1.0 }
    public var contentImage: (any BrowserImage)? { activePresentation.render.content.image }
    public var usesSublayers: Bool { activePresentation.render.content.usesSublayers }

    func beginFrame() {
        currentFrameID += 1
        measure.setFrame(currentFrameID)
    }

    public var presentedFrame: PresentedFrame {
        return presentedFrame(frameID: currentFrameID)
    }

    private func presentedFrame(frameID: Int) -> PresentedFrame {
        PresentedFrame(
            revision: PresentedRevision(content: contentRevision, sequence: presentSequence),
            frameID: frameID,
            content: activePresentation.render.content,
            viewport: PresentedViewport(
                contentOffset: ContentOffset(scroll: activePresentation.scroll.scroll * pageZoom),
                scale: ContentScale(display: display.scale, page: pageZoom),
                canvasColor: canvasColor,
                scrollbar: activeSidebar
            )
        )
    }

    public var onPresent: ((PresentedFrame) -> Void)?
    private var lastTileScroll: CGFloat = .nan

    public var canvasColor: BrowserColor {
        return activePresentation.colors.canvas
    }

    private var activeScrollbar: ScrollbarGeometry? {
        let contentHeight: CGFloat = windowSize.height
        guard contentHeight > 0 else { return nil }
        return ScrollbarGeometry(
            docHeight: activePresentation.scroll.maxScroll * pageZoom + contentHeight,
            contentHeight: contentHeight,
            contentWidth: windowSize.width,
            scroll: activePresentation.scroll.scroll * pageZoom
        )
    }

    public var activeSidebar: (frame: Rect, color: BrowserColor)? {
        guard let geometry: ScrollbarGeometry = activeScrollbar,
            let bar = scrollbarBarRect(geometry, forcedColors: activePresentation.colors.preferences.usesForcedColors),
            case .rrect(let rect, _, let color) = bar
        else { return nil }
        return (rect, color)
    }

    private var needsComposite: Bool = false
    private var needsRaster: Bool = false
    private var needsDraw: Bool = false
    private var needsAnimationFrame: Bool = true
    private var needsScrollPaint: Bool = false
    private var pendingScrollTarget: CGFloat? = nil
    private var compositeGeneration: UInt64 = 0
    private var compositeInFlight: Bool = false
    private var currentFrameID: Int = 0
    private var needsTileContinuation: Bool = false
    private var tileContinuationPasses: UInt = 0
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

    let rasterScheduler: RasterScheduler = RasterScheduler()

    private struct LayerRasterKey: Hashable {
        let left: CGFloat
        let top: CGFloat
        let right: CGFloat
        let bottom: CGFloat
        let content: [Int]
    }

    public init(tracePath: String? = nil) {
        measure = MeasureTime(path: tracePath)
        usesAsyncLayout = ProcessInfo.processInfo.environment["SAKA_ASYNC_LAYOUT"] == "1"
        rasterScheduler.measure = measure
        measure.noteThread("main")
    }

    public func newTab(_ url: WebURL) {
        let tab: BrowserTab = BrowserTab(
            tabHeight: windowSize.height,
            tabWidth: windowSize.width
        )
        tab.browser = self
        tab.prefersDark = prefersDark
        tab.forcedColors = forcedColors
        tab.load(url)
        activeTab = tab
        tabs.append(tab)
        contentRevision += 1
        dispatchPresent(frameID: currentFrameID)
        startAnimationTimer()
    }

    public func closeTab(_ tab: BrowserTab) {
        guard let index: Int = tabs.firstIndex(where: { $0 === tab }) else { return }
        tabs.remove(at: index)
        tab.browser = nil
        defer { tab.rootFrame.closePage() }
        guard tab === activeTab else { return }
        guard !tabs.isEmpty else {
            activeTab = nil
            pauseAnimationTimer()
            contentRevision += 1
            dispatchPresent(frameID: currentFrameID)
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
            estimatedFrameTime: estimatedFrameTime,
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
            setNeedsAnimationFrame(tab)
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
        dispatchPresent(frameID: currentFrameID)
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
        guard needsAnimationFrame else {
            return
        }
        if !compositeInFlight, flushScrollPaint() {
            return
        }
        let now: Date = Date()
        let allowsDuringPreview: Bool = ResizePreviewPolicy.allowsLayoutDuringPreview(
            asyncLayout: usesAsyncLayout
        )
        if resizePreview.presentPreview(size: windowSize, now: now) {
            cancelPreviewPresent()
            dispatchPresent(frameID: currentFrameID)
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
        frameStartTime = Date()
        activeTab?.runAnimationFrame(at: time)
    }

    public func advanceFrame() {
        animationTick()
    }

    public var isRenderIdle: Bool {
        let layoutInFlight: Bool = activeTab?.allFrames.contains(where: { $0.isLayoutInFlight }) ?? false
        return !compositeInFlight && !needsComposite && !needsRaster && !needsDraw
            && !needsTileContinuation && !layoutInFlight
    }

    func commit(tab: BrowserTab, data: FrameSnapshot) {
        guard tab === activeTab else { return }
        contentRevision += 1
        let paintChanged: Bool = data.display.revision != activePresentation.display.paintRevision
        activePresentation.display.displayList = data.display.ops
        activePresentation.scroll.scroll = data.scroll.scroll
        activePresentation.scroll.interestTop = data.scroll.interestTop
        activePresentation.scroll.interestBottom = data.scroll.interestBottom
        activePresentation.scroll.maxScroll = data.scroll.maxScroll
        activePresentation.colors = PageColors(
            preferences: data.preferences,
            canvasBackground: data.display.canvasBackground
        )
        activePresentation.display.paintRevision = data.display.revision
        activePresentation.display.compositedUpdates = data.display.updates ?? [:]

        if let updates = data.display.updates, !updates.isEmpty {
            activePresentation.display.effectRevision += 1
        }

        if paintChanged {
            onWillChange?()
        }

        if let updates = data.display.updates, !updates.isEmpty, applyEffectFastPath(updates) { return }

        if data.display.updates == nil {
            setNeedsComposite()
        } else {
            setNeedsDrawOnly()
        }

        scheduleRasterAndDraw()
    }

    func commitEffects(_ effects: [NodeKey: EffectUpdate], of tab: BrowserTab) {
        guard tab === activeTab, !activePresentation.display.displayList.isEmpty else { return }
        contentRevision += 1
        activePresentation.display.compositedUpdates = effects
        activePresentation.display.effectRevision += 1
        guard !applyEffectFastPath(effects) else { return }
        setNeedsDrawOnly()
        scheduleRasterAndDraw()
    }

    private func applyEffectFastPath(_ updates: [NodeKey: EffectUpdate]) -> Bool {
        guard activePresentation.render.content.usesSublayers,
            !needsComposite, !needsRaster, !needsDraw, !compositeInFlight,
            LayerEffectStrategy.windowCanApply(updates)
        else { return false }
        let layers: [RasterLayer] = activePresentation.render.composite.layers
        let effectStrategies: [LayerEffectStrategy] = layers.map({ LayerEffectStrategy.resolve($0, updates: updates) })
        guard LayerEffectStrategy.reachesEveryNode(of: updates, in: layers, effectStrategies) else { return false }
        for (index, info) in effectStrategies.enumerated() where info.kind == .window {
            if layers[index].effect.image == nil { return false }
        }
        activePresentation.render.content.placements = RasterDrawList.placements(layers, effectStrategies: effectStrategies)
        dispatchPresent(frameID: currentFrameID)
        return true
    }

    private func dispatchPresent(frameID: Int) {
        measure.start("present.main", category: .present, frame: frameID)
        presentSequence += 1
        onPresent?(presentedFrame(frameID: frameID))
        measure.stop("present.main")
    }

    private func resolvePendingHover() {
        guard let pending = pendingHover else { return }
        let adjustedY: CGFloat = pending.y / pageZoom + activeTabScroll
        if let hit = activeTab?.accessibilityTree?.hitTest(x: pending.x / pageZoom, y: adjustedY) {
            if hoveredA11yNode == nil || hit.node.key != hoveredA11yNode!.node.key {
                needsSpeakHoveredNode = true
            }
            hoveredA11yNode = hit
        }
        pendingHover = nil
    }

    private func scheduleRasterAndDraw() {
        guard needsComposite || needsRaster || needsDraw else { return }

        resolvePendingHover()

        if compositeInFlight {
            return
        }

        let paintRevision: UInt = activePresentation.display.paintRevision
        let canReuseLayers: Bool =
            !activePresentation.render.composite.layers.isEmpty
            && activePresentation.render.composite.paintRevision == paintRevision
            && activePresentation.display.compositedUpdates.isEmpty
        let wantsComposite: Bool = needsComposite && !canReuseLayers

        let scrollState: ScrollState = ScrollState(
            scroll: activePresentation.scroll.scroll,
            interestTop: activePresentation.scroll.interestTop,
            interestBottom: activePresentation.scroll.interestBottom,
            maxScroll: activePresentation.scroll.maxScroll
        )

        let inputs: RasterInput = RasterInput(
            scene: RasterScene(
                displayList: activePresentation.display.displayList,
                compositedUpdates: activePresentation.display.compositedUpdates,
                previousLayers: activePresentation.render.composite.layers,
            ),
            settings: RasterSettings(
                viewport: Viewport(
                    windowSize: windowSize,
                    scale: ContentScale(display: display.scale, page: pageZoom),
                    colorSpace: display.colorSpace
                ),
                colors: activePresentation.colors,
                flags: RasterInvalidation(needsComposite: wantsComposite, needsDraw: needsDraw),
                accessibility: AccessibilityBounds(hoveredBounds: hoveredA11yNode?.absoluteBounds(), readBounds: accessibilityFocusNode?.absoluteBounds())
            ),
            scrollState: scrollState
        )

        let signature: FrameSignature = FrameSignature(
            viewport: FrameViewport(
                scroll: activePresentation.scroll.scroll,
                size: windowSize,
                scale: ContentScale(display: display.scale, page: pageZoom)
            ),
            revisions: FrameRevisions(
                paint: activePresentation.display.paintRevision,
                effects: activePresentation.display.effectRevision
            ),
            preferences: activePresentation.colors.preferences,
            accessibility: AccessibilityBounds(hoveredBounds: hoveredA11yNode?.absoluteBounds(), readBounds: accessibilityFocusNode?.absoluteBounds())
        )
        if signature == activePresentation.render.signature && !needsTileContinuation {
            needsComposite = false
            needsRaster = false
            needsDraw = false
            frameStartTime = .distantPast
            return
        }

        let frameID: Int = currentFrameID
        let compositeStart: UInt64 = measure.timestamp()

        if !needsTileContinuation { tileContinuationPasses = 0 }
        needsTileContinuation = false

        if wantsComposite {
            compositeGeneration &+= 1
        }
        let source: RenderedSource = RenderedSource(
            generation: compositeGeneration,
            layoutSize: activeTab?.rootFrame.paintedLayoutSize ?? .zero
        )
        compositeInFlight = true
        if wantsComposite || canReuseLayers {
            needsComposite = false
        }
        needsRaster = false
        needsDraw = false

        let frameStart: Date = frameStartTime
        frameStartTime = .distantPast
        let owner: BrowserTab? = activeTab

        let measure: MeasureTime = self.measure
        let installWait: RasterInstallWait = RasterInstallWait()
        rasterScheduler.schedule(
            RasterScheduler.Job(
                trace: TraceContext(frame: frameID, measure: measure),
                plan: { (store: TileStore) -> RasterPlan in
                    let planStart: UInt64 = measure.timestamp()
                    measure.interval(
                        "raster.queueWait",
                        MeasureTime.SpanInterval(start: compositeStart, end: planStart, category: .raster, frame: frameID)
                    )
                    measure.start("raster.plan", category: .raster, frame: frameID)

                    measure.start("raster.composite", category: .raster, frame: frameID)
                    var layers: [RasterLayer] =
                        inputs.settings.flags.needsComposite
                        ? RasterCompositor.compute(inputs, measure: measure, frame: frameID)
                        : inputs.scene.previousLayers
                    measure.stop("raster.composite")

                    let scale: ContentScale = inputs.settings.viewport.scale
                    let tabHeight: CGFloat = inputs.settings.viewport.windowSize.height
                    let prefetch: CGFloat = 2 * RasterLayer.tileSize
                    let viewportHeight: CGFloat = tabHeight / scale.page
                    let viewportWidth: CGFloat = inputs.settings.viewport.windowSize.width
                    let region: RasterRegion = RasterRegion(
                        hint: Rect(
                            left: 0,
                            top: inputs.scrollState.scroll - prefetch,
                            right: viewportWidth,
                            bottom: inputs.scrollState.scroll + viewportHeight + prefetch
                        ),
                        visible: Rect(
                            left: 0,
                            top: inputs.scrollState.scroll,
                            right: viewportWidth,
                            bottom: inputs.scrollState.scroll + viewportHeight
                        )
                    )

                    let effectStrategies: [LayerEffectStrategy] = layers.map {
                        LayerEffectStrategy.resolve($0, updates: inputs.scene.compositedUpdates)
                    }
                    let usesSublayers: Bool = !effectStrategies.contains {
                        $0.kind == .blendFallback || $0.kind == .scrollFallback
                    }

                    measure.start("raster.plan.tiles", category: .raster, frame: frameID)
                    var strips: [TileStrip] = []
                    var deferred: Bool = false
                    if usesSublayers {
                        store.beginComposite(
                            viewportTop: inputs.scrollState.scroll,
                            viewportBottom: inputs.scrollState.scroll + viewportHeight
                        )
                        var budget: RasterBudget = RasterBudget(RasterLayer.rasterCapPerComposite)

                        for index in layers.indices where effectStrategies[index].kind == .flat {
                            strips.append(contentsOf: layers[index].rasterIfNeeded(
                                index: index,
                                grid: TileGrid(scale: scale),
                                store: store,
                                region: region,
                                budget: &budget
                            ))
                            layers[index].pruneTiles(
                                keepTop: inputs.scrollState.scroll - 4 * RasterLayer.tileSize,
                                keepBottom: inputs.scrollState.scroll + viewportHeight + 4 * RasterLayer.tileSize
                            )
                        }

                        deferred = budget.remaining == 0
                    }

                    measure.stop("raster.plan.tiles")
                    measure.stop("raster.plan")

                    return RasterPlan(
                        composition: RasterComposition(
                            inputs: inputs,
                            layers: layers,
                            effectStrategies: effectStrategies,
                            usesSublayers: usesSublayers,
                        ),
                        batch: TileBatch(
                            strips: strips,
                            tabHeight: tabHeight,
                            deferred: deferred
                        )
                    )
                },
                install: { (store: TileStore, plan: RasterPlan, images: [(any BrowserImage)?]) -> RasterOutput in
                    var layers: [RasterLayer] = plan.composition.layers
                    let effectStrategies: [LayerEffectStrategy] = plan.composition.effectStrategies
                    let inputs: RasterInput = plan.composition.inputs

                    measure.start("raster.install", category: .raster, frame: frameID)
                    if plan.composition.usesSublayers {
                        measure.start("raster.install.tiles", category: .raster, frame: frameID)
                        for (i, strip) in plan.batch.strips.enumerated() {
                            guard let stripImage = images[i] else { continue }
                            for key in strip.tiles {
                                guard let tile = stripImage.cropped(
                                    to: TileStrip.sliceRect(
                                        for: key,
                                        in: strip.bounds,
                                        grid: TileGrid(scale: inputs.settings.viewport.scale)
                                    )
                                ) else { continue }
                                layers[strip.layerIndex].tiles[key.index] = tile
                                store.insert(tile, key: key)
                            }
                        }
                        measure.stop("raster.install.tiles")
                        measure.counter("tiles", [
                            "scroll": Int(inputs.scrollState.scroll),
                            "hits": store.hits,
                            "misses": store.misses,
                            "missNew": store.missNew,
                            "missStale": store.missStale,
                            "missEvicted": store.missEvicted,
                            "entries": store.entryCount,
                            "pixels": store.retainedPixels,
                            "layers": layers.count,
                            "flat": effectStrategies.filter({ $0.kind == .flat }).count
                        ], frame: frameID)
                        if plan.batch.deferred {
                            store.markDeferred()
                        }
                        measure.start("raster.effect", category: .raster, frame: frameID)
                        for index in layers.indices where effectStrategies[index].kind == .window {
                            RasterEffectCache.update(
                                &layers[index],
                                target: inputs.settings.viewport.target(
                                    scale: inputs.settings.viewport.scale.effective
                                ),
                                blur: effectStrategies[index].blur
                            )
                        }
                        measure.stop("raster.effect")
                    }

                    let drawList: [DisplayOp] = RasterDrawList.compute(layers: layers, inputs: inputs)
                    let regionTop: CGFloat = inputs.scrollState.scroll
                    var contentImage: (any BrowserImage)? = nil

                    if !plan.composition.usesSublayers && inputs.settings.flags.needsDraw {
                        let regionHeight: CGFloat = plan.batch.tabHeight
                        measure.start("raster.bitmap")
                        contentImage = inputs.settings.flags.needsDraw
                            ? BitmapRenderer.render(
                                size: Size(
                                    width: inputs.settings.viewport.windowSize.width,
                                    height: regionHeight
                                ),
                                target: inputs.settings.viewport.target(
                                    scale: inputs.settings.viewport.scale.display
                                ),
                                backgroundColor: inputs.settings.colors.canvas
                            ) { r in
                                r.saveState()
                                ContentTransform(
                                    pageZoom: inputs.settings.viewport.scale.page,
                                    scroll: regionTop
                                ).apply(to: r)
                                renderDisplayList(drawList, renderer: r)
                                r.restoreState()
                            }
                            : nil
                        measure.stop("raster.bitmap")
                    }
                    measure.stop("raster.install")
                    installWait.noteInstallEnd(measure.timestamp())

                    return RasterOutput(
                        compositedLayers: layers,
                        drawList: drawList,
                        content: RenderedContent(
                            placements: plan.composition.usesSublayers ? RasterDrawList.placements(layers, effectStrategies: effectStrategies) : [],
                            image: contentImage,
                            usesSublayers: plan.composition.usesSublayers,
                            source: source
                        ),
                        needsMoreTiles: store.needsMoreTiles
                    )
                },
                then: { [weak self, weak owner] (output: RasterOutput) in
                    guard let self = self else { return }
                    let mainHopStart: UInt64 = self.measure.timestamp()
                    if let wait: (start: UInt64, end: UInt64) = installWait.takeWait(endedAt: mainHopStart) {
                        self.measure.interval("raster.installWait", MeasureTime.SpanInterval(start: wait.start, end: wait.end, category: .raster, frame: frameID))
                    }
                    if let owner {
                        var presentation: TabPresentation = owner.presentation
                        presentation.render.composite.layers =
                            output.compositedLayers ?? presentation.render.composite.layers
                        if wantsComposite {
                            presentation.render.composite.paintRevision = paintRevision
                        }
                        if let drawList: [DisplayOp] = output.drawList {
                            presentation.render.drawList = drawList
                        }
                        if inputs.settings.flags.needsDraw || output.content.usesSublayers {
                            presentation.render.content = output.content
                        }
                        presentation.render.signature = signature
                        owner.presentation = presentation

                        if owner === self.activeTab {
                            if inputs.settings.flags.needsDraw || output.content.usesSublayers {
                                self.dispatchPresent(frameID: frameID)
                            }
                            if output.content.usesSublayers, output.needsMoreTiles, self.tileContinuationPasses < 8 {
                                self.tileContinuationPasses += 1
                                self.needsTileContinuation = true
                                self.needsRaster = true
                            }
                            if self.commitedPrefersDark != inputs.settings.colors.preferences.prefersDark {
                                self.commitedPrefersDark = inputs.settings.colors.preferences.prefersDark
                            }
                            if self.commitedForcedColors != inputs.settings.colors.preferences.usesForcedColors {
                                self.commitedForcedColors = inputs.settings.colors.preferences.usesForcedColors
                            }
                        }
                    }

                    self.updateAccessibility()
                    self.measure.interval(
                        "composite_raster_and_draw",
                        MeasureTime.SpanInterval(
                            start: compositeStart,
                            end: self.measure.timestamp(),
                            category: .frame,
                            frame: frameID
                        ),
                        args: ["owner": owner == nil ? 0 : 1]
                    )
                    self.compositeInFlight = false
                    if frameStart != .distantPast {
                        let elapsed: TimeInterval = Date().timeIntervalSince(frameStart)
                        self.recentFrameTimes.append(elapsed)
                        if self.recentFrameTimes.count > self.frameHistorySize {
                            self.recentFrameTimes.removeFirst()
                        }
                        let avg: Double = self.recentFrameTimes.reduce(0, +) / Double(self.recentFrameTimes.count)
                        self.estimatedFrameTime = max(avg, self.FRAME_BUDGET)
                    }
                    if self.needsComposite || self.needsRaster || self.needsDraw {
                        self.scheduleRasterAndDraw()
                    }
                    if !self.compositeInFlight {
                        self.scheduleScrollPaint()
                    }
                }
            )
        )
    }

    func setNeedsComposite() {
        lastTileScroll = .nan
        needsComposite = true
        needsRaster = true
        needsDraw = true
    }

    func setNeedsDrawOnly() {
        needsDraw = true
    }

    func navigationStateChanged() {
        onWillChange?()
    }

    func setNeedsAnimationFrame(_ tab: BrowserTab) {
        if tab === activeTab {
            needsAnimationFrame = true
        }
    }

    public func applyScroll(_ scroll: CGFloat) {
        guard showsScrollBeforeRepaint(scroll) else {
            scheduleScrollPaint()
            return
        }
        activePresentation.scroll.scroll = scroll

        if activePresentation.render.content.usesSublayers {
            dispatchPresent(frameID: currentFrameID)
            scheduleScrollPaint()
            let step: CGFloat = RasterLayer.tileSize
            if lastTileScroll.isNaN || abs(scroll - lastTileScroll) >= step {
                lastTileScroll = scroll
                setNeedsDrawOnly()
                scheduleRasterAndDraw()
            }
        } else {
            setNeedsDrawOnly()
            scheduleRasterAndDraw()
        }
    }

    public func applyScrollAndUpdateInterest(scroll: CGFloat, interestTop: CGFloat, interestBottom: CGFloat) {
        guard showsScrollBeforeRepaint(scroll) else {
            scheduleScrollPaint()
            return
        }
        activePresentation.scroll.scroll = scroll
        activePresentation.scroll.interestTop = interestTop
        activePresentation.scroll.interestBottom = interestBottom
        setNeedsDrawOnly()
        scheduleRasterAndDraw()
    }

    private func showsScrollBeforeRepaint(_ scroll: CGFloat) -> Bool {
        guard let frame: Frame = activeTab?.rootFrame, frame.scrollNeedsPaint() else {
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
        let target: CGFloat = pendingScrollTarget ?? activeTab?.rootFrame.scroll ?? 0
        pendingScrollTarget = nil
        if activeTab?.rootFrame.repaintForScroll() ?? false {
            return true
        }
        activePresentation.scroll.scroll = target
        dispatchPresent(frameID: currentFrameID)
        return false
    }

    public func togglePrefersDark() {
        prefersDark = !prefersDark
        activeTab?.prefersDark = prefersDark
    }

    public func toggleForcedColors() {
        forcedColors = !forcedColors
        activeTab?.forcedColors = forcedColors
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
        needsComposite = false
        needsRaster = false
        needsDraw = false
        if activePresentation.render.content.image == nil && !activePresentation.render.content.usesSublayers {
            setNeedsComposite()
        } else if let sig = activePresentation.render.signature,
            sig.viewport.size != windowSize || sig.viewport.scale.display != display.scale || sig.viewport.scale.page != pageZoom {
            setNeedsComposite()
        }
        needsAnimationFrame = true
        activeTab?.runAnimationFrame()
        contentRevision += 1
        dispatchPresent(frameID: currentFrameID)
    }

    private func speakText(_ text: String) {
        speech.speak(text)
    }

    private func speakDocument() {
        guard let tree = activeTab?.accessibilityTree else { return }
        var text: String = "Here the document contents: "
        for node in treeToList(tree) {
            if !node.text.isEmpty { text += "\n" + node.text }
        }
        speech.stop()
        speakText(text)
    }

    public func advanceAccessibility() {
        guard accessibilityIsOn, let tree = activeTab?.accessibilityTree else { return }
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

        setNeedsDrawOnly()
        scheduleRasterAndDraw()
    }

    func forgetSpoken(_ freed: [NodeID], in dom: DOMTree) {
        announced.forget(freed, of: dom.id)
    }

    private func speakNode(_ node: AccessibilityNode, _ prefix: String) {
        let text: String = prefix + node.text
        if !text.isEmpty { speakText(text) }
    }

    func updateAccessibility() {
        guard accessibilityIsOn, let tab: BrowserTab = activeTab, let tree: AccessibilityNode = tab.accessibilityTree else { return }

        if !hasSpokenDocument {
            speakDocument()
            hasSpokenDocument = true
        }

        let allNodes: [AccessibilityNode] = treeToList(tree)
        announced.keepOnly(Set(tab.allFrames.map(\.dom.id) + allNodes.map(\.node.dom.id)))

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

        let currentFocus: NodeKey? = tab.focus?.ref.key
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
        activeTab?.needsAccessibility = true
        hoveredA11yNode = nil
        accessibilityFocusNode = nil
        needsSpeakHoveredNode = false
    }

    public func handleHover(_ input: MouseInput) {
        activeTab?.move(input)
        guard accessibilityIsOn, activeTab?.accessibilityTree != nil else { return }
        pendingHover = input.position
        setNeedsDrawOnly()
        scheduleRasterAndDraw()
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
