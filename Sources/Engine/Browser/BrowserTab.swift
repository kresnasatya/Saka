import Foundation

// MARK: - BrowserTab

@MainActor
public final class BrowserTab: Identifiable {
    var tabID: TabID { link.tabID }
    var standIn: StandIn { link.standIn }
    public nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
    let link: any TabLink
    weak var browser: Browser? {
        didSet {
            link.readNow({ $0.browser = browser })
            updateSettings(browser?.settings(for: self))
        }
    }
    private var shown: TabShown = TabShown()

    public var tabHeight: CGFloat { shown.sent.size.height }
    public var tabWidth: CGFloat { shown.sent.size.width }
    public var url: WebURL! { shown.facts.url }
    public var title: String { shown.facts.title }
    public var isSecure: Bool { shown.facts.isSecure }
    public var isNotSecure: Bool { shown.facts.isNotSecure }
    public var isLoaded: Bool { shown.facts.isLoaded }
    public var isLoading: Bool { shown.facts.isLoading }
    public var didYouMean: WebURL? { shown.facts.didYouMean }
    public var canGoBack: Bool { shown.facts.canGoBack }
    public var canGoForward: Bool { shown.facts.canGoForward }
    public var cursor: CursorKind { shown.look.cursor }
    var accessibility: AccessibilityTree? { shown.look.accessibility }

    init(
        tabHeight: CGFloat, tabWidth: CGFloat, services: TabServices = TabServices.standard, lane: FrameLane? = nil, measure: MeasureTime? = nil
    ) {
        let content: TabContent = TabContent(tabHeight: tabHeight, tabWidth: tabWidth, services: services, lane: lane, measure: measure)
        self.link = LocalTabLink(content: content)
        shown.sent.size = Size(width: tabWidth, height: tabHeight)
        let sequence: TabSequence = TabSequence()
        let tabID: TabID = content.laneID
        content.emit = { [weak self, tabID] (update: TabUpdate) -> Void in
            let envelope: TabUpdateEnvelope = TabUpdateEnvelope(tab: tabID, sequence: sequence.next(), update: update)
            MainActor.assumeIsolated({ self?.receive(envelope) })
        }
        content.publishFacts()
    }

    func receive(_ envelope: TabUpdateEnvelope) {
        guard envelope.sequence > shown.inbox.lastSequence else { return }
        shown.inbox.lastSequence = envelope.sequence
        if let browser { browser.tabUpdated(envelope, of: self) } else { apply(envelope.update) }
    }

    func apply(_ update: TabUpdate) {
        switch update {
        case .facts(let facts): shown.facts = facts
        case .cursor(let kind): shown.look.cursor = kind
        case .accessibility(let tree): shown.look.accessibility = tree
        case .answer(let token, let answer): shown.inbox.answer(token, answer)?(answer)
        case .needsAnimationFrame, .willPaint, .scrolled, .forgotten: break
        }
    }

    // MARK: - Questions

    // The answer comes as an update, and `answer` runs when it arrives.
    public func selectedText(answer: @escaping (String) -> Void) {
        ask(.selectedText, { if case .text(let text) = $0 { answer(text) } })
    }

    public func linkURL(at x: CGFloat, y: CGFloat, answer: @escaping (WebURL?) -> Void) {
        ask(.linkURL(x: x, y: y), { if case .link(let url) = $0 { answer(url) } })
    }

    public func scrollbarCommands(answer: @escaping ([DisplayOp]) -> Void) {
        ask(.scrollbarCommands, { if case .commands(let commands) = $0 { answer(commands) } })
    }

    private func ask(_ question: TabQuestion, _ handler: @escaping (TabAnswer) -> Void) {
        link.send(.ask(question, token: shown.inbox.wait(handler)))
    }

    // MARK: - Commands

    public func load(_ url: WebURL, payload: String? = nil) { link.send(.load(url, payload: payload)) }
    public func open(_ address: TypedAddress) { link.send(.open(address)) }
    public func dismissDidYouMean() { link.send(.dismissDidYouMean) }
    public func reload() { link.send(.reload) }
    public func goBack() { link.send(.goBack) }
    public func goForward() { link.send(.goForward) }

    public func resize(width: CGFloat, height: CGFloat) {
        shown.sent.size = Size(width: width, height: height)
        link.send(.resize(width: width, height: height))
    }

    public func scrollAt(x: CGFloat, y: CGFloat, deltaY: CGFloat) { link.send(.scrollAt(x: x, y: y, deltaY: deltaY)) }
    public func scrollBy(deltaY: CGFloat) { link.send(.scrollBy(deltaY: deltaY)) }
    public func scrollTo(offset: CGFloat) { link.send(.scrollTo(offset: offset)) }
    public func blur() { link.send(.blur) }
    public func advanceTab(isBackward: Bool = false) { link.send(.advanceTab(isBackward: isBackward)) }
    public func pressText(x: CGFloat, y: CGFloat, clickCount: Int) { link.send(.pressText(x: x, y: y, clickCount: clickCount)) }
    public func dragText(x: CGFloat, y: CGFloat) { link.send(.dragText(x: x, y: y)) }
    public func releaseText() { link.send(.releaseText) }
    public func hover(x: CGFloat, y: CGFloat) {
        pointStandIn(at: Point(x: x, y: y))
        link.send(.hover(x: x, y: y))
    }

    public func clearHover() {
        standIn.point(at: nil)
        link.send(.clearHover)
    }

    public func move(_ input: MouseInput) {
        pointStandIn(at: input.position)
        link.send(.mouseMove(input))
    }

    // The stand-in draws hover and animations while the page does not answer, so it hears of the pointer from the window.
    private func pointStandIn(at position: Point) {
        let zoom: CGFloat = browser?.frameLane.read({ $0.tabs[tabID]?.look.zoom }) ?? 1
        standIn.point(at: Point(x: position.x / zoom, y: position.y / zoom))
    }

    // The stand-in tells the window its cursor at once, and the page learns which one is shown.
    func showStandInCursor(_ kind: CursorKind) {
        guard kind != shown.look.cursor else { return }
        link.send(.shownCursor(kind))
        let envelope: TabUpdateEnvelope = TabUpdateEnvelope(tab: tabID, sequence: shown.inbox.lastSequence, update: .cursor(kind))
        if let browser { browser.tabUpdated(envelope, of: self) } else { apply(.cursor(kind)) }
    }
    public func press(_ input: MouseInput) { link.send(.mousePress(input)) }
    public func release(_ input: MouseInput) { link.send(.mouseRelease(input)) }
    public func click(x: CGFloat, y: CGFloat) { link.send(.click(x: x, y: y)) }
    public func releaseKey(_ input: KeyInput) { link.send(.releaseKey(input)) }
    public func runAnimationFrame(at time: TimeInterval? = nil) { link.send(.animationFrame(at: time)) }

    // The page answers a key press with an update: `unused` runs when it did not use the key.
    public func pressKey(_ input: KeyInput, unused: (() -> Void)? = nil) {
        let token: Int = shown.inbox.wait({ if case .used(false) = $0 { unused?() } })
        link.send(.pressKey(input, token: token))
    }

    func zoomBy(_ increment: Bool) { link.send(.zoomBy(increment: increment)) }
    func resetZoom() { link.send(.resetZoom) }
    func setZoom(_ zoom: CGFloat) { link.send(.setZoom(zoom)) }
    func startPendingLayout() { link.send(.startPendingLayout) }
    func flushScrollPaint() { link.send(.flushScrollPaint) }
    func scheduleScrollPaint() { link.send(.scheduleScrollPaint) }

    func updateSettings(_ settings: TabSettings?) {
        guard settings != shown.sent.settings else { return }
        shown.sent.settings = settings
        link.send(.settings(settings))
    }

    func needAccessibility() { link.send(.needAccessibility) }
    func setPrefersDark(_ value: Bool) { link.send(.prefersDark(value)) }
    func setForcedColors(_ value: Bool) { link.send(.forcedColors(value)) }
    func close() { link.send(.close) }
}
