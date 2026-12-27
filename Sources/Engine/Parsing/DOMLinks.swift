import Foundation

struct DOMLinks {
    weak var layoutBox: LayoutBox?
    weak var tab: BrowserTab?
    var treeRevision: UInt64
    var documents: DOMDocuments

    init() {
        self.layoutBox = nil
        self.tab = nil
        self.treeRevision = 0
        self.documents = DOMDocuments()
    }
}
