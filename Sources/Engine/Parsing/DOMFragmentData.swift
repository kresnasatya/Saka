// MARK: - DOMFragmentData

// DOM §4.5 "Document", §4.7 "DocumentFragment" and §4.8 "ShadowRoot"
struct DOMFragmentData {
    enum Mode: String {
        case open
        case closed
    }

    var host: NodeID?
    var mode: Mode
    var isDocument: Bool = false
}

extension DOMFragmentData {
    init() {
        self.host = nil
        self.mode = .open
    }
}
