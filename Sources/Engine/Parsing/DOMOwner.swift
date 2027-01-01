// MARK: - DOMOwner

struct DOMOwner {
    private(set) weak var tab: BrowserTab?
    private(set) var fieldPattern: FieldPattern = FieldPattern()

    init() {}

    @MainActor
    init(tab: BrowserTab?) {
        self.tab = tab
        if let tab: BrowserTab { fieldPattern = tab.fieldPattern }
    }
}
