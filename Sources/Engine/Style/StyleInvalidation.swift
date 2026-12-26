import Foundation

@MainActor
enum StyleInvalidation {

    static func markNodeAndAncestors(_ node: DOMRef) {
        node.style.markAll()
        markAncestorStyles(node)
    }

    static func markSubtreeAndAncestors(_ node: DOMRef) {
        markSubtree(node)
        markAncestorStyles(node)
    }

    static func markNode(_ node: DOMRef) {
        node.style.markAll()
        setAncestorFlags(node)
    }

    static func markDocument(_ root: DOMRef) {
        for node in shadowIncludingTree(root) {
            node.style.markAll()
        }
    }

    static func markDependents(_ root: DOMRef, on dependency: StyleDependencies) -> Bool {
        var marked: Bool = false
        for node in shadowIncludingTree(root) where node.style.dependencies.contains(dependency) {
            markNode(node)
            marked = true
        }
        return marked
    }

    private static func markSubtree(_ node: DOMRef) {
        for target in shadowIncludingTree(node) {
            profiler.count("style.invalidate.subtree.nodes")
            target.style.markAll()
        }
    }

    private static func markAncestorStyles(_ node: DOMRef) {
        var current: DOMRef? = node.flatParent
        while let ancestor = current {
            ancestor.style.markAll()
            ancestor.style.markDirtyDescendants()
            current = ancestor.flatParent
        }
    }

    private static func setAncestorFlags(_ node: DOMRef) {
        var current: DOMRef? = node.flatParent
        while let ancestor = current, !ancestor.style.hasDirtyDescendant {
            ancestor.style.markDirtyDescendants()
            current = ancestor.flatParent
        }
    }
}
