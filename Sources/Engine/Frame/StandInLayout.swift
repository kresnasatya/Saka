import Foundation

// MARK: - StandInLayout

struct StandInLayout {
    private(set) var tree: LayoutTree
    private var isOwn: Bool = false
    let size: Size

    init(tree: LayoutTree, size: Size) {
        self.tree = tree
        self.size = size
    }

    mutating func makeOwnTree(margin: Size) {
        guard !isOwn else { return }
        isOwn = true
        tree = Self.emptyTree(like: tree)
        tree[document: tree.rootID].page.margin = margin
    }

    mutating func takeTree() -> LayoutTree {
        var taken: LayoutTree = Self.emptyTree(like: tree)
        swap(&taken, &tree)
        return taken
    }

    func changes(_ count: Int) -> LayoutDomChanges? {
        guard let key: LayoutInputsKey = tree.inputs.key else { return nil }
        let next: LayoutInputsKey = LayoutInputsKey(
            document: key.document, domRevision: key.domRevision, imageRevision: key.imageRevision, styleEpoch: key.styleEpoch &+ 1
        )
        return LayoutDomChanges(nodes: [], key: next, facts: LayoutDomFacts(count: count, mode: tree.inputs.mode, reusesPrevious: true))
    }

    mutating func install(_ outcome: LayoutOutcome) {
        if let laidOut: LayoutTree = outcome.tree { tree = laidOut }
    }

    private static func emptyTree(like tree: LayoutTree) -> LayoutTree {
        return LayoutTree(root: tree.domID(of: tree.rootID), inputs: tree.inputs)
    }
}
