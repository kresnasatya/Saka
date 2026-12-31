import Foundation

// MARK: - NodeKey

public struct NodeKey: Hashable, Sendable {
    let document: DocumentID
    let node: NodeID
}
