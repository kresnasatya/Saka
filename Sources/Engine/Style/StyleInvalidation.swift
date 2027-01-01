import Foundation

enum StyleInvalidation {

    static func markNodeAndAncestors(_ node: DOMRef) {
        node.dom[marks: node.id].markAll()
        markAncestorStyles(node)
    }

    static func markSubtreeAndAncestors(_ node: DOMRef) {
        markSubtree(node)
        markAncestorStyles(node)
    }

    static func markNode(_ node: DOMRef) {
        node.dom[marks: node.id].markAll()
        setAncestorFlags(node)
    }

    static func markDocument(_ root: DOMRef) {
        for node in shadowIncludingTree(root) {
            node.dom[marks: node.id].markAll()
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
            target.dom[marks: target.id].markAll()
        }
    }

    private static func markAncestorStyles(_ node: DOMRef) {
        var current: DOMRef? = node.flatParent
        while let ancestor = current {
            ancestor.dom[marks: ancestor.id].markAll()
            ancestor.dom[marks: ancestor.id].markDirtyDescendants()
            current = ancestor.flatParent
        }
    }

    private static func setAncestorFlags(_ node: DOMRef) {
        var current: DOMRef? = node.flatParent
        while let ancestor = current, !ancestor.marks.hasDirtyDescendant {
            ancestor.dom[marks: ancestor.id].markDirtyDescendants()
            current = ancestor.flatParent
        }
    }
}
