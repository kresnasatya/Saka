import Foundation

struct DOMLinks {
    weak var tab: BrowserTab?
    var treeRevision: UInt64
    var documents: DOMDocuments

    init() {
        self.tab = nil
        self.treeRevision = 0
        self.documents = DOMDocuments()
    }
}
