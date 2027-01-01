// MARK: - DOMOwner

struct DOMOwner {
    private(set) weak var tab: TabContent?
    private(set) var fieldPattern: FieldPattern = FieldPattern()

    init() {}

    @MainActor
    init(tab: TabContent?) {
        self.tab = tab
        if let tab: TabContent { fieldPattern = tab.fieldPattern }
    }
}
