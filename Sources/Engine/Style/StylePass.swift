import Foundation

// MARK: - StylePass

final class StylePass {
    let cascade: StyleCascade
    let snapshot: StyleSnapshot
    let columns: StyleColumns
    var progress: StyleProgress

    init(cascade: StyleCascade, snapshot: StyleSnapshot, columns: StyleColumns) {
        self.cascade = cascade
        self.snapshot = snapshot
        self.columns = columns
        let document: DocumentMetrics = DocumentMetrics(rootFontSize: TextStyle.initial.font.size, viewport: cascade.media.viewport)
        self.progress = StyleProgress(surroundings: StyleSurroundings(document: document, table: cascade.table))
    }

    func setRootFontSize(_ size: CGFloat) {
        progress.surroundings.document = DocumentMetrics(rootFontSize: size, viewport: cascade.media.viewport)
    }

    func parentStyle(of index: Int) -> ComputedStyle? {
        return snapshot.flatParent(of: index).map({ columns.computed($0) })
    }

    // MARK: - Marks

    func markChildren(of index: Int) {
        for child: NodeID in snapshot.flatChildren(of: index) { columns.markAll(child.index) }
    }

    func markParentDependents(of index: Int) {
        for child: NodeID in snapshot.flatChildren(of: index) where columns.dependencies(child.index).contains(.parent) {
            columns.markAll(child.index)
        }
    }

    func markDependents(under root: Int, on dependency: StyleDependencies) {
        var order: [Int] = []
        snapshot.preorder(from: root, into: &order)
        for index: Int in order where columns.dependencies(index).contains(dependency) {
            columns.markAll(index)
            var current: Int? = snapshot.flatParent(of: index)
            while let ancestor: Int = current, !columns.hasDirtyDescendant(ancestor) {
                columns.markDirtyDescendants(ancestor)
                current = snapshot.flatParent(of: ancestor)
            }
        }
    }
}
