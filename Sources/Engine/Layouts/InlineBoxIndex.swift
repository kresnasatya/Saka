import Foundation

// MARK: - InlineBoxIndex

struct InlineBoxIndex {
    private let tree: LayoutTree
    private var placed: [NodeID: [PlacedInlineBox]] = [:]

    init(_ tree: LayoutTree) {
        self.tree = tree
        for line: LayoutID in tree.liveIDs where tree.isLine(line) {
            for box: InlineBox in tree.currentInlineBoxes(line) ?? tree[line: line].content.boxes {
                placed[box.dom, default: []].append(PlacedInlineBox(line: line, box: box))
            }
        }
    }

    func boxes(of node: NodeID) -> [InlineBox] {
        return (placed[node] ?? []).map({ (item: PlacedInlineBox) -> InlineBox in
            let geometry: InlineBoxGeometry = item.box.geometry
            return InlineBox(
                dom: item.box.dom,
                fragment: item.box.fragment,
                geometry: InlineBoxGeometry(x: geometry.x, y: tree.y(item.line) + geometry.y, width: geometry.width),
                text: item.box.text
            )
        })
    }
}

// MARK: - PlacedInlineBox

private struct PlacedInlineBox {
    let line: LayoutID
    let box: InlineBox
}
