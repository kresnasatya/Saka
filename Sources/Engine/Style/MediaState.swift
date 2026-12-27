import Foundation

struct MediaState {
    var queries: Set<MediaQuery>
    var matches: [MediaQuery: Bool]
    var reported: MediaFeatures?

    init() {
        self.queries = []
        self.matches = [:]
        self.reported = nil
    }
}
