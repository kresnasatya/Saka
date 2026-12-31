import Foundation

// MARK: - AnnouncedContent

struct AnnouncedContent {
    var liveTexts: [NodeKey: String] = [:]
    var alerts: [NodeKey: String] = [:]
    var focus: NodeKey?

    private var isEmpty: Bool { liveTexts.isEmpty && alerts.isEmpty && focus == nil }

    mutating func forget(_ freed: [NodeID], of document: DocumentID) {
        guard !isEmpty else { return }
        for id: NodeID in freed {
            let key: NodeKey = NodeKey(document: document, node: id)
            liveTexts[key] = nil
            alerts[key] = nil
            if focus == key { focus = nil }
        }
    }

    mutating func keepOnly(_ documents: Set<DocumentID>) {
        liveTexts = liveTexts.filter({ documents.contains($0.key.document) })
        alerts = alerts.filter({ documents.contains($0.key.document) })
        if let focus: NodeKey, !documents.contains(focus.document) { self.focus = nil }
    }
}
