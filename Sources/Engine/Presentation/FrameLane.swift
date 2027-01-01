import Foundation

// MARK: - FrameLane

public final class FrameLane: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    let measure: MeasureTime
    private let scheduler: RasterScheduler = RasterScheduler()
    private var state: FrameLaneState = FrameLaneState()

    init(measure: MeasureTime) {
        self.measure = measure
        scheduler.measure = measure
    }

    // MARK: - What is shown

    public var presentedFrame: PresentedFrame { read({ $0.frame($0.output.numbers.frame) }) }

    public func showFrames(with show: (@Sendable (PresentedFrame) -> Void)?) {
        lock.withLock({ state.output.onPresent = show })
    }

    func read<Value>(_ body: (FrameLaneState) -> Value) -> Value {
        return lock.withLock({ body(state) })
    }

    var isIdle: Bool {
        return read({ !$0.work.isInFlight && $0.work.needs.isEmpty && !$0.work.tiles.goesOn && $0.output.numbers.unread == 0 })
    }

    // MARK: - Finished frames

    func reportFrames(to report: @escaping @Sendable (FinishedFrame) -> Void) {
        lock.withLock({ state.output.onFinish = report })
    }

    func noteReportRead() {
        lock.withLock({ state.output.numbers.unread -= 1 })
    }

    // MARK: - Window

    func setWindow(size: Size) {
        lock.withLock({ state.window.size = size })
    }

    func setDisplay(_ display: DisplayInfo) {
        lock.withLock({ state.window.display = display })
    }

    func setAccessibility(_ bounds: AccessibilityBounds) {
        lock.withLock({ state.window.accessibility = bounds })
    }

    // MARK: - Tabs

    func open(_ tab: TabID, zoom: CGFloat) {
        var presentation: TabPresentation = .empty
        presentation.look.zoom = zoom
        lock.withLock({ state.tabs.open(tab, presentation) })
    }

    func close(_ tab: TabID) {
        lock.withLock({ state.tabs.close(tab) })
    }

    func activate(_ tab: TabID?) {
        lock.withLock({
            state.tabs.active = tab
            state.work.needs = RasterNeeds()
        })
    }

    func needFirstFrame() {
        lock.withLock({
            let render: TabRenderState = state.tabs.current.render
            let wasShown: Bool = render.content.image != nil || render.content.usesSublayers
            let fits: Bool = render.signature.map({ $0.viewport.size == state.window.size && $0.viewport.scale == state.scale }) ?? true
            if !wasShown || !fits { needAll() }
        })
    }

    func setZoom(_ zoom: CGFloat, of tab: TabID) {
        lock.withLock({ state.tabs.update(tab, { $0.look.zoom = zoom }) })
    }

    // MARK: - Frames

    func beginFrame() -> Int {
        return lock.withLock({
            state.output.numbers.frame += 1
            return state.output.numbers.frame
        })
    }

    func beginPageFrame() {
        lock.withLock({ state.output.pace.begin() })
    }

    func presentAgain(withNewContent isNew: Bool = false) {
        lock.withLock({
            if isNew { state.output.numbers.content += 1 }
            present()
        })
    }

    func commit(_ data: FrameSnapshot, of tab: TabID) {
        lock.withLock({
            guard tab == state.tabs.active, data.layout.time >= state.tabs.current.look.standInTime else { return }
            state.tabs.current.look.standInTime = 0
            show(data)
        })
    }

    func standIn(_ data: FrameSnapshot, of tab: TabID) {
        lock.withLock({
            guard tab == state.tabs.active else { return }
            let scroll: CGFloat = state.tabs.current.scroll.scroll
            state.tabs.current.look.standInTime = data.layout.time
            show(data, scrolledTo: scroll)
        })
    }

    private func show(_ data: FrameSnapshot, scrolledTo scroll: CGFloat? = nil) {
        state.output.numbers.content += 1
        var shown: TabPresentation = state.tabs.current
        let updates: [NodeKey: EffectUpdate] = data.display.updates ?? [:]
        shown.display.displayList = data.display.ops
        shown.display.compositedUpdates = updates
        shown.display.revisions.paint = data.display.revision
        if !updates.isEmpty { shown.display.revisions.effects += 1 }
        shown.display.layoutSize = data.layout.size
        shown.scroll = data.scroll
        if let scroll: CGFloat { shown.scroll.scroll = scroll }
        shown.look.colors = PageColors(preferences: data.preferences, canvasBackground: data.display.canvasBackground)
        state.tabs.current = shown

        if !updates.isEmpty, showEffects(updates) { return }
        if data.display.updates == nil { needAll() } else { state.work.needs.draw = true }
        schedule()
    }

    func commitEffects(_ effects: [NodeKey: EffectUpdate], of tab: TabID, at standInTime: TimeInterval? = nil) {
        lock.withLock({
            guard tab == state.tabs.active, !state.tabs.current.display.displayList.isEmpty else { return }
            state.output.numbers.content += 1
            state.tabs.update(tab, {
                if let standInTime: TimeInterval { $0.look.standInTime = max($0.look.standInTime, standInTime) }
                $0.display.compositedUpdates = effects
                $0.display.revisions.effects += 1
            })
            guard !showEffects(effects) else { return }
            state.work.needs.draw = true
            schedule()
        })
    }

    func drawAgain() {
        lock.withLock({
            state.work.needs.draw = true
            schedule()
        })
    }

    // MARK: - Scrolling

    func scroll(to offset: CGFloat) {
        lock.withLock({
            state.tabs.current.scroll.scroll = offset
            if state.tabs.current.render.content.usesSublayers {
                present()
                let last: CGFloat = state.work.tiles.lastScroll
                guard last.isNaN || abs(offset - last) >= RasterLayer.tileSize else { return }
                state.work.tiles.lastScroll = offset
            }
            state.work.needs.draw = true
            schedule()
        })
    }

    func scroll(to offset: CGFloat, interestTop: CGFloat, interestBottom: CGFloat) {
        lock.withLock({
            var scroll: ScrollState = state.tabs.current.scroll
            scroll.scroll = offset
            scroll.interestTop = interestTop
            scroll.interestBottom = interestBottom
            state.tabs.current.scroll = scroll
            state.work.needs.draw = true
            schedule()
        })
    }

    func presentScrolled(to offset: CGFloat) {
        lock.withLock({
            state.tabs.current.scroll.scroll = offset
            present()
        })
    }

    // MARK: - With the lock

    private func needAll() {
        state.work.tiles.lastScroll = .nan
        state.work.needs = .all
    }

    private func present(frame: Int? = nil) {
        let number: Int = frame ?? state.output.numbers.frame
        measure.start("present.frame", category: .present, frame: number)
        state.output.numbers.sequence += 1
        state.output.onPresent?(state.frame(number))
        measure.stop("present.frame")
    }

    private func showEffects(_ updates: [NodeKey: EffectUpdate]) -> Bool {
        let render: TabRenderState = state.tabs.current.render
        guard render.content.usesSublayers, state.work.needs.isEmpty, !state.work.isInFlight,
            LayerEffectStrategy.windowCanApply(updates)
        else { return false }
        let layers: [RasterLayer] = render.composite.layers
        let strategies: [LayerEffectStrategy] = layers.map({ LayerEffectStrategy.resolve($0, updates: updates) })
        guard LayerEffectStrategy.reachesEveryNode(of: updates, in: layers, strategies) else { return false }
        for (index, strategy) in strategies.enumerated() where strategy.kind == .window && layers[index].effect.image == nil { return false }
        state.tabs.current.render.content.placements = RasterDrawList.placements(layers, effectStrategies: strategies)
        present()
        return true
    }

    private func schedule() {
        guard let tab: TabID = state.tabs.active else {
            state.work.needs = RasterNeeds()
            return
        }
        guard !state.work.needs.isEmpty, !state.work.isInFlight else { return }
        let shown: TabPresentation = state.tabs.current
        let canReuseLayers: Bool = !shown.render.composite.layers.isEmpty
            && shown.render.composite.paintRevision == shown.display.revisions.paint
            && shown.display.compositedUpdates.isEmpty
        let composites: Bool = state.work.needs.composite && !canReuseLayers
        let signature: FrameSignature = FrameSignature(
            viewport: FrameViewport(scroll: shown.scroll.scroll, size: state.window.size, scale: state.scale),
            revisions: shown.display.revisions,
            preferences: shown.look.colors.preferences,
            accessibility: state.window.accessibility
        )
        let frameStart: Date? = state.output.pace.takeStart()
        guard signature != shown.render.signature || state.work.tiles.goesOn else {
            state.work.needs = RasterNeeds()
            return
        }

        let input: RasterInput = rasterInput(of: shown, RasterInvalidation(needsComposite: composites, needsDraw: state.work.needs.draw))
        state.work.tiles.begin()
        if composites { state.work.generation &+= 1 }
        state.work.isInFlight = true
        state.work.needs = RasterNeeds()
        let rasterizer: FrameRasterizer = FrameRasterizer(
            input: input,
            source: RenderedSource(generation: state.work.generation, layoutSize: shown.display.layoutSize),
            trace: TraceContext(frame: state.output.numbers.frame, measure: measure),
            queuedAt: measure.timestamp()
        )
        run(RasterTicket(tab: tab, rasterizer: rasterizer, signature: signature, frameStart: frameStart))
    }

    private func rasterInput(of shown: TabPresentation, _ flags: RasterInvalidation) -> RasterInput {
        return RasterInput(
            scene: RasterScene(
                displayList: shown.display.displayList,
                compositedUpdates: shown.display.compositedUpdates,
                previousLayers: shown.render.composite.layers
            ),
            settings: RasterSettings(
                viewport: Viewport(windowSize: state.window.size, scale: state.scale, colorSpace: state.window.display.colorSpace),
                colors: shown.look.colors,
                flags: flags,
                accessibility: state.window.accessibility
            ),
            scrollState: shown.scroll
        )
    }

    private func run(_ ticket: RasterTicket) {
        scheduler.schedule(RasterScheduler.Job(
            trace: ticket.rasterizer.trace,
            plan: { (store: TileStore) -> RasterPlan in ticket.rasterizer.plan(in: store) },
            install: { (store: TileStore, plan: RasterPlan, images: [(any BrowserImage)?]) -> RasterOutput in
                ticket.rasterizer.install(plan, images, in: store)
            },
            then: { [weak self] (output: RasterOutput) in self?.finish(ticket, output) }
        ))
    }

    // MARK: - Results

    private func finish(_ ticket: RasterTicket, _ output: RasterOutput) {
        let report: (@Sendable (FinishedFrame) -> Void)? = lock.withLock({
            let isOpen: Bool = state.tabs[ticket.tab] != nil
            install(ticket, output)
            measure.interval(
                "composite_raster_and_draw",
                MeasureTime.SpanInterval(
                    start: ticket.rasterizer.queuedAt,
                    end: measure.timestamp(),
                    category: .frame,
                    frame: ticket.rasterizer.trace.frame
                ),
                args: ["owner": isOpen ? 1 : 0]
            )
            state.work.isInFlight = false
            if let start: Date = ticket.frameStart { state.output.pace.end(startedAt: start) }
            schedule()
            if state.output.onFinish != nil { state.output.numbers.unread += 1 }
            return state.output.onFinish
        })
        report?(FinishedFrame(tab: ticket.tab, preferences: ticket.rasterizer.input.settings.colors.preferences))
    }

    private func install(_ ticket: RasterTicket, _ output: RasterOutput) {
        let flags: RasterInvalidation = ticket.rasterizer.input.settings.flags
        let hasContent: Bool = flags.needsDraw || output.content.usesSublayers
        state.tabs.update(ticket.tab, {
            if let layers: [RasterLayer] = output.compositedLayers { $0.render.composite.layers = layers }
            if flags.needsComposite { $0.render.composite.paintRevision = ticket.signature.revisions.paint }
            if let drawList: [DisplayOp] = output.drawList { $0.render.drawList = drawList }
            if hasContent { $0.render.content = output.content }
            $0.render.signature = ticket.signature
        })
        guard ticket.tab == state.tabs.active else { return }
        if hasContent { present(frame: ticket.rasterizer.trace.frame) }
        if output.content.usesSublayers, output.needsMoreTiles, state.work.tiles.continueIfAllowed() { state.work.needs.raster = true }
    }
}
