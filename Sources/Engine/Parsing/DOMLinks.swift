import Foundation

struct DOMLinks {
    let id: DocumentID
    weak var tab: BrowserTab?
    var treeRevision: UInt64
    var documents: DOMDocuments

    init(id: DocumentID) {
        self.id = id
        self.tab = nil
        self.treeRevision = 0
        self.documents = DOMDocuments()
    }
}
