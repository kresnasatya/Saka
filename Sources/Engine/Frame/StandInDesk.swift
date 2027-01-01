import Foundation

// MARK: - StandInDesk

final class StandInDesk: @unchecked Sendable {
    private static let firstRevision: UInt = 1 << 32

    private let tab: TabID
    private var order: StandInOrder?
    private var work: StandInPicture?
    private var paint: (caches: [FrameID: PaintCacheStore], revision: UInt) = ([:], StandInDesk.firstRevision)

    init(tab: TabID) {
        self.tab = tab
    }

    func draw(at time: TimeInterval, _ given: StandInOrder) {
        if order !== given {
            order = given
            work = given.picture
            paint.caches = [:]
        }
        let measure: MeasureTime = given.frameLane.measure
        let lane: TraceLane = measure.beginThreadLane("browser.render")
        defer { lane.end() }
        measure.start("standIn.tick", category: .frame, frame: nil)
        defer { measure.stop("standIn.tick") }
        guard let step: StandInStep = work?.animate(to: time, RenderTrace(measure: measure, frame: nil)) else { return }
        if step.repaints {
            repaint(at: time, given.frameLane)
        } else if !step.effects.isEmpty {
            given.frameLane.commitEffects(step.effects, of: tab, at: time)
        }
    }

    private func repaint(at time: TimeInterval, _ frameLane: FrameLane) {
        guard let work: StandInPicture else { return }
        paint.revision += 1
        var lent: [FrameID: PaintCacheStore] = [:]
        swap(&lent, &paint.caches)
        let pages: PaintPages = PaintPages(root: work.root, all: work.frames.mapValues(\.page))
        let job: PaintJob = PaintJob(pages, window: work.window, revision: paint.revision, caches: lent)
        guard let painted: PaintedPage = CommittedGeometry.read({ job.run() }) else { return }
        paint.caches = painted.caches
        let shown: FrameSnapshot = work.shown
        let data: FrameSnapshot = FrameSnapshot(
            scroll: shown.scroll,
            display: DisplaySnapshot(
                ops: painted.ops, updates: nil, revision: paint.revision, canvasBackground: shown.display.canvasBackground
            ),
            preferences: shown.preferences,
            layout: PaintedLayout(size: shown.layout.size, time: time)
        )
        frameLane.standIn(data, of: tab)
    }
}
