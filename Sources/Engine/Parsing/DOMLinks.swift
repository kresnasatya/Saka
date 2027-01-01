import Foundation

struct DOMLinks {
    let id: DocumentID
    var owner: DOMOwner
    var treeRevision: UInt64
    var documents: DOMDocuments

    init(id: DocumentID) {
        self.id = id
        self.owner = DOMOwner()
        self.treeRevision = 0
        self.documents = DOMDocuments()
    }
}
