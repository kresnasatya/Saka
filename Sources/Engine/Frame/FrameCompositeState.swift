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
        defer { isNeededForPaint = false }
        let effects: [NodeKey: EffectUpdate] = takeEffects(of: document)
        return isNeeded || isNeededForPaint ? nil : effects
    }

    mutating func takeEffects(of document: DocumentID) -> [NodeKey: EffectUpdate] {
        defer { updates.removeAll() }
        return Dictionary(uniqueKeysWithValues: updates.map({ (NodeKey(document: document, node: $0.key), $0.value) }))
    }
}
