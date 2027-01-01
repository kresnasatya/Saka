// MARK: - AppliedStyles

struct AppliedStyles {
    private(set) var nodes: [NodeID] = []
    private var old: PrePassStyles = PrePassStyles()

    var count: Int { nodes.count }

    mutating func record(_ node: NodeID, old style: ComputedStyle) {
        nodes.append(node)
        old.append(style)
    }

    mutating func recordInherited(_ node: NodeID, oldText: TextStyle) {
        nodes.append(node)
        old.append(text: oldText)
    }

    func oldStyle(at index: Int, new: ComputedStyle) -> ComputedStyle {
        switch old[index] {
        case .full(let style):
            return style
        case .text(let text):
            var style: ComputedStyle = new
            style.text = text
            return style
        }
    }
}
