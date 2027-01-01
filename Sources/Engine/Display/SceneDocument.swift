import Foundation

// MARK: - SceneDocument

struct SceneDocument {
    let page: PaintDocument
    var highlights: [LayoutID: [Rect]] = [:]
    var keptByTransforms: Set<LayoutID> = []
    var numbering: ListNumbering = ListNumbering()

    init(_ shown: PaintPage) {
        self.page = shown.document
        self.highlights = Self.highlights(shown.document.marks, in: shown.tree)
        self.keptByTransforms = Self.keptByTransforms(shown)
    }

    func ref(_ id: LayoutID, in tree: LayoutTree) -> PaintNodeRef {
        return page.ref(tree.domID(of: id))
    }

    private static func highlights(_ marks: PaintMarks, in tree: LayoutTree) -> [LayoutID: [Rect]] {
        guard let selection: TextSelection = marks.selection, !selection.isCollapsed else { return [:] }
        let text: PageText = PageText(tree, scrolledBy: marks.scrollOffsets)
        guard let span: TextSpan = text.span(covering: [selection.anchor, selection.focus]) else { return [:] }
        return text.highlights(in: span)
    }

    private static func keptByTransforms(_ shown: PaintPage) -> Set<LayoutID> {
        let marks: PaintMarks = shown.document.marks
        var kept: Set<LayoutID> = []
        for node: NodeID in marks.transformed.union(marks.index.animations.nodes(animating: .transform)) {
            var current: LayoutID? = shown.tree.primaryLayout(for: node)
            while let id: LayoutID = current, kept.insert(id).inserted {
                current = shown.tree.parentID(of: id)
            }
        }
        return kept
    }
}
