import Foundation

// MARK: - StylePass

struct StylePass {
    let cascade: StyleCascade
    let snapshot: StyleSnapshot
    var columns: StyleColumns
    var progress: StyleProgress

    init(_ input: consuming StyleInput) {
        self.cascade = input.cascade
        self.snapshot = input.snapshot
        self.columns = StyleColumns(styles: input.styles, marks: input.marks)
        let document: DocumentMetrics = DocumentMetrics(rootFontSize: TextStyle.initial.font.size, viewport: input.cascade.media.viewport)
        self.progress = StyleProgress(surroundings: StyleSurroundings(document: document, table: input.cascade.table))
    }

    consuming func finish() -> StyleResult {
        return StyleResult(styled: columns.styled, applied: progress.applied, marks: columns.marks)
    }

    mutating func setRootFontSize(_ size: CGFloat) {
        progress.surroundings.document = DocumentMetrics(rootFontSize: size, viewport: cascade.media.viewport)
    }

    func parentStyle(_ parent: Int?) -> ComputedStyle? {
        return parent.map({ columns.computed($0) })
    }

    // MARK: - Marks

    mutating func markChildren(of index: Int) {
        for child: NodeID in snapshot.flatChildren(of: index) { columns.markAll(child.index) }
    }

    mutating func markParentDependents(of index: Int) {
        for child: NodeID in snapshot.flatChildren(of: index) where columns.dependencies(child.index).contains(.parent) {
            columns.markAll(child.index)
        }
    }

    mutating func markDependents(under root: Int, on dependency: StyleDependencies) {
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
