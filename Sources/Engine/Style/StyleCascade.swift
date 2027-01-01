import Foundation

// MARK: - StyleScope

struct StyleScope {
    let direct: Set<NodeID>

    var isEmpty: Bool { direct.isEmpty }

    func matches(_ node: DOMRef) -> Bool {
        direct.contains(node.id)
    }
}

// MARK: - StyleCascade

final class StyleCascade {
    let rules: TreeRules
    let media: MediaFeatures
    let scope: StyleScope?
    private var pass: StylePass

    var ancestorKeys: AncestorSelectorKeys { pass.ancestorKeys }
    var appliedNodes: [DOMRef] { pass.applied.nodes }
    var tree: NodeID? {
        get { pass.tree }
        set { pass.tree = newValue }
    }

    var surroundings: StyleSurroundings { pass.surroundings }

    init(
        rules: TreeRules,
        media: MediaFeatures,
        scope: StyleScope?,
        table: StyleTable = StyleTable()
    ) {
        self.rules = rules
        self.media = media
        self.scope = scope
        let document: DocumentMetrics = DocumentMetrics(rootFontSize: TextStyle.initial.font.size, viewport: media.viewport)
        self.pass = StylePass(surroundings: StyleSurroundings(document: document, table: table))
    }

    func pushAncestor(_ snapshot: StyleSnapshot, _ index: Int) -> [SelectorKey] {
        return pass.ancestorKeys.push(snapshot, index)
    }

    func popAncestor(_ keys: [SelectorKey]) {
        pass.ancestorKeys.pop(keys)
    }

    func setRootFontSize(_ size: CGFloat) {
        pass.surroundings.document = DocumentMetrics(rootFontSize: size, viewport: media.viewport)
    }

    func record(_ node: DOMRef, old: ComputedStyle) {
        pass.applied.nodes.append(node)
        pass.applied.oldStyles.append(old)
    }

    func recordInherited(_ node: DOMRef, oldText: TextStyle) {
        pass.applied.nodes.append(node)
        pass.applied.oldStyles.append(text: oldText)
    }

    func oldStyle(at index: Int) -> ComputedStyle {
        switch pass.applied.oldStyles[index] {
        case .full(let style):
            return style
        case .text(let text):
            var style: ComputedStyle = appliedNodes[index].style.computed
            style.text = text
            return style
        }
    }
}

// MARK: - StylePass

private struct StylePass {
    var ancestorKeys: AncestorSelectorKeys = AncestorSelectorKeys()
    var applied: (nodes: [DOMRef], oldStyles: PrePassStyles) = ([], PrePassStyles())
    var surroundings: StyleSurroundings
    var tree: NodeID?
}
