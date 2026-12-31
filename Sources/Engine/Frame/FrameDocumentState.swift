import Foundation

struct FrameDocumentState {
    var meta: DocumentMeta
    var dom: DOMTree
    var sheets: StylesheetState
    var resources: ResourceState

    init(dom: DOMTree) {
        self.meta = DocumentMeta()
        self.dom = dom
        self.sheets = StylesheetState()
        self.resources = ResourceState()
    }

    func replaced(by newDOM: DOMTree) -> FrameDocumentState {
        var next: FrameDocumentState = FrameDocumentState(dom: newDOM)
        next.meta = meta
        next.resources.network = resources.network
        return next
    }
}
