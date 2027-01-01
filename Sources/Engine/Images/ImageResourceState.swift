import Foundation

struct ImageResourceState {
    var backgroundFetches: [String: PageWork]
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
        for fetch: PageWork in backgroundFetches.values { fetch.cancel() }
        requests.abortAll()
    }
}
