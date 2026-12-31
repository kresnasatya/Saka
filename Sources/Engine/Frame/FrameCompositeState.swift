import Foundation

struct FrameCompositeState: Sendable {
    var updates: [NodeID: EffectUpdate]
    var isNeeded: Bool
    var isNeededForPaint: Bool

    init() {
        self.updates = [:]
        self.isNeeded = false
        self.isNeededForPaint = false
    }

    mutating func takeUpdates(of document: DocumentID) -> [NodeKey: EffectUpdate]? {
        defer {
            updates.removeAll()
            isNeededForPaint = false
        }
        guard !isNeeded, !isNeededForPaint else { return nil }
        return Dictionary(uniqueKeysWithValues: updates.map({ (NodeKey(document: document, node: $0.key), $0.value) }))
    }
}
