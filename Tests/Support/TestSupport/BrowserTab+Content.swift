import Foundation

@testable import Engine

// MARK: - The page side of a tab

extension BrowserTab {
    @MainActor var content: TabContent { (link as! LocalTabLink).content }

    @MainActor var rootFrame: Frame { content.rootFrame }
    @MainActor var rootFrameID: FrameID { content.rootFrameID }
    @MainActor var focusedFrame: Frame { content.focusedFrame }
    @MainActor var focusedFrameID: FrameID { content.focusedFrameID }
    @MainActor var allFrames: [Frame] { content.allFrames }
    @MainActor var nodes: DOMRef { content.nodes }
    @MainActor var document: LayoutTree? { content.document }
    @MainActor var displayList: [DisplayOp] { content.displayList }
    @MainActor var focus: ElementRef? { content.focus }
    @MainActor var pageZoom: CGFloat { content.pageZoom }
    @MainActor var frameTime: TimeInterval { content.frameTime }
    @MainActor var history: SessionHistory { content.history }
    @MainActor var taskRunner: TaskRunner { content.taskRunner }
    @MainActor var renderLane: RenderLane { content.renderLane }
    @MainActor var styleTable: StyleTable { content.styleTable }
    @MainActor var messagePorts: MessagePortStore { content.messagePorts }
    @MainActor var workers: WorkerStore { content.workers }
    @MainActor var services: TabServices { content.services }
    @MainActor var sessionStorage: SessionStorage { content.sessionStorage }
    @MainActor var laneID: TabID { content.laneID }
    @MainActor var hasVisitedURLs: Bool { content.hasVisitedURLs }
    @MainActor var watchesLayout: Bool { content.watchesLayout }
    @MainActor var needsAccessibility: Bool {
        get { content.needsAccessibility }
        set { content.needsAccessibility = newValue }
    }
    @MainActor var prefersDark: Bool {
        get { content.prefersDark }
        set { content.prefersDark = newValue }
    }
    @MainActor var forcedColors: Bool {
        get { content.forcedColors }
        set { content.forcedColors = newValue }
    }
    @MainActor var accessibilityTree: AccessibilityNode? { content.accessibilityTree }
    @MainActor var pointer: PointerState { content.pointer }

    @MainActor var selectedText: String { content.selectedText }
    @MainActor func linkURL(at x: CGFloat, y: CGFloat) -> WebURL? { content.linkURL(at: x, y: y) }
    @MainActor func scrollbarCommands() -> [DisplayOp] { content.scrollbarCommands() }

    @MainActor func frame(_ id: FrameID?) -> Frame? { content.frame(id) }
    @MainActor func page(_ ref: PageRef) -> Frame? { content.page(ref) }
    @MainActor func removeFrame(_ id: FrameID) { content.removeFrame(id) }
    @MainActor func setFocusedFrame(_ frame: Frame) { content.setFocusedFrame(frame) }
    @MainActor func markVisited(_ url: String) { content.markVisited(url) }
    @MainActor func hasVisited(_ url: String) -> Bool { content.hasVisited(url) }
    @MainActor func confirmsResubmit() -> Bool { content.confirmsResubmit() }
    @MainActor func beginFrame(at time: TimeInterval? = nil) { content.beginFrame(at: time) }
    @MainActor func deliverPointerMove() { content.deliverPointerMove() }
    @MainActor func paintAndCommit() { content.paintAndCommit() }
    @MainActor func perform(_ work: @escaping PageHost.Work) { content.perform(work) }
    @MainActor func later(_ delay: TimeInterval, _ work: @escaping PageHost.Work) -> PageWork { content.later(delay, work) }
    @MainActor func fetch<Value: Sendable>(
        _ work: @escaping @Sendable () async -> Value, then: @escaping @MainActor @Sendable (Value) -> Void
    ) -> PageWork {
        return content.fetch(work, then: then)
    }
}
