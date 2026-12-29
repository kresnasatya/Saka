// MARK: - DocumentWriting

struct DocumentWriting {
    enum Target: String {
        case script
        case page
        case closed
        case ignored
    }

    var page: WrittenMarkup?
    var besideScripts: [NodeID: WrittenMarkup] = [:]
    var parserScripts: Set<NodeID> = []
    var hasReplacedPage: Bool = false
}
