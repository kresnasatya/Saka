import Foundation

// MARK: - PaintJob

struct PaintJob {
    let pages: PaintPages
    private var caches: [FrameID: PaintCacheStore]
    let window: PaintWindow
    let revision: UInt

    init(_ pages: PaintPages, window: PaintWindow, revision: UInt, caches: consuming [FrameID: PaintCacheStore]) {
        self.pages = pages
        self.caches = caches
        self.window = window
        self.revision = revision
    }

    consuming func run() -> PaintedPage? {
        guard let root: PaintPage = pages.all[pages.root], var builder: PaintSceneBuilder = PaintSceneBuilder(pages) else { return nil }
        let frame: Int = profiler.measure("paint.scene.build", { builder.build(pages.root, window: window) ?? 0 })
        let sink: PaintBuildSink = builder.sink
        profiler.count("paint.scene.nodes", by: sink.scenes.reduce(0, { (total: Int, scene: PaintFrame) -> Int in total + scene.nodes.count }))

        var lent: [PaintCacheStore] = []
        for owner: FrameID in sink.owners { lent.append(caches.removeValue(forKey: owner) ?? PaintCacheStore()) }
        var pass: PaintPass = PaintPass(scene: PaintScene(frames: sink.scenes), caches: consume lent)
        var session: PaintSession = PaintSession(document: root.document.id, paint: revision, epoch: root.view.epoch, window: window)
        var ops: [DisplayOp] = []
        profiler.measure("paint.pass", { pass.paint(frame, into: &ops, session: &session) })
        profiler.count("paint.ops.count", by: ops.count)

        for (index, owner): (Int, FrameID) in sink.owners.enumerated() { caches[owner] = pass.caches[index] }
        return PaintedPage(ops: ops, window: window, bottom: root.tree.selfRect(root.tree.rootID).bottom, caches: caches)
    }
}
