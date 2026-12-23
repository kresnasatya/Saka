import Foundation

struct ImageResourceState {
    var requestedBackgrounds: Set<String>
    var backgroundCache: [String: any BrowserImage]
    var lazy: [NodeID]

    init() {
        self.requestedBackgrounds = []
        self.backgroundCache = [:]
        self.lazy = []
    }
}
