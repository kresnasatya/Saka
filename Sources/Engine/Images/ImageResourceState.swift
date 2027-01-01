import Foundation

struct ImageResourceState {
    var backgroundFetches: [String: Task<Void, Never>]
    var backgroundCache: [String: any BrowserImage]
    var lazy: [NodeID]
    var requests: ImageRequests

    init() {
        self.backgroundFetches = [:]
        self.backgroundCache = [:]
        self.lazy = []
        self.requests = ImageRequests()
    }

    func abortAll() {
        for fetch: Task<Void, Never> in backgroundFetches.values { fetch.cancel() }
        requests.abortAll()
    }
}
