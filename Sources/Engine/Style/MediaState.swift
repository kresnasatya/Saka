import Foundation

struct MediaState {
    var queries: Set<MediaQuery>
    var matches: [MediaQuery: Bool]

    init() {
        self.queries = []
        self.matches = [:]
    }
}
