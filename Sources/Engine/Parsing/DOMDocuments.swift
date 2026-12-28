// MARK: - DOMDocuments

struct DOMDocuments {
    var pageDoctype: NodeID?
    var hasOthers: Bool = false
    // HTML §4.12.3 "appropriate template contents owner document"
    var ofTemplates: NodeID?
    // DOM §4.4 "node document", for the top of each tree that is in no document. A node without an entry
    // belongs to the page.
    private(set) var owners: [NodeID: NodeID] = [:]

    mutating func setOwner(_ document: NodeID?, of top: NodeID) {
        guard hasOthers else { return }
        owners[top] = document
    }

    mutating func forget(_ freed: [NodeID]) {
        guard hasOthers else { return }
        for id: NodeID in freed { owners[id] = nil }
    }
}
