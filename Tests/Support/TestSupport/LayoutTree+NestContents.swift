@testable import Engine

// MARK: - LayoutTree

extension LayoutTree {
    @MainActor
    mutating func nestContents(of block: LayoutID, depth: Int) {
        let contents: [LayoutID] = childrenIDs(of: block)
        var parent: LayoutID = block
        for _ in 0..<depth {
            let id: LayoutID = append(kind: .block(BlockData()), dom: domID(of: rootID), parent: parent, previous: nil)
            setChildren([id], of: parent)
            parent = id
        }
        setChildren(contents, of: parent)
    }
}
