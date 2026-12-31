// MARK: - FrameSnapshots

@MainActor
struct FrameSnapshots {
    var restyle: StyleSnapshot?
    private var query: StyleSnapshot?

    mutating func forQueries(in dom: DOMTree) -> StyleSnapshot {
        guard var snapshot: StyleSnapshot = query else {
            let snapshot: StyleSnapshot = profiler.measure("style.snapshot.query.build", { StyleSnapshotBuilder.build(dom: dom) })
            query = snapshot
            return snapshot
        }
        guard snapshot.revision != dom.revision else { return snapshot }
        query = nil
        profiler.measure("style.snapshot.query.update", { StyleSnapshotBuilder.update(&snapshot, dom: dom) })
        query = snapshot
        return snapshot
    }
}
