// MARK: - ImageRequests

struct ImageRequests {
    // HTML §4.8.4.3: the current request is the one that is shown, the pending one takes its place when it is there.
    struct Pair {
        var current: ImageRequest
        var pending: ImageRequest?

        var latest: ImageRequest { pending ?? current }
    }

    private(set) var pairs: [NodeID: Pair] = [:]
    private var fetches: [NodeID: Task<Void, Never>] = [:]
    private var lastNumber: Int = 0

    var loading: [NodeID] { pairs.filter({ $0.value.latest.state == .loading }).map(\.key) }

    // HTML §4.8.4.3.5: nil stands for a request that is already on its way.
    mutating func begin(_ url: WebURL?, for image: NodeID) -> ImageRequest? {
        let old: Pair? = pairs[image]
        if let latest: ImageRequest = old?.latest, latest.state == .loading, let url: WebURL, latest.url?.toString() == url.toString() { return nil }
        abort(image)
        lastNumber += 1
        let request: ImageRequest = ImageRequest(number: lastNumber, url: url, state: url == nil ? .broken : .loading)
        if url != nil, let shown: ImageRequest = old?.current, shown.state == .complete {
            pairs[image] = Pair(current: shown, pending: request)
        } else {
            pairs[image] = Pair(current: request, pending: nil)
        }
        return request
    }

    func isLatest(_ request: ImageRequest, of image: NodeID) -> Bool {
        return pairs[image]?.latest.number == request.number
    }

    mutating func setState(_ state: ImageRequest.State, of image: NodeID) {
        guard var request: ImageRequest = pairs[image]?.latest else { return }
        request.state = state
        if state.isFinished { fetches[image] = nil }
        if state.isFinished || pairs[image]?.pending == nil {
            pairs[image] = Pair(current: request, pending: nil)
        } else {
            pairs[image]?.pending = request
        }
    }

    mutating func adopt(_ request: ImageRequest, for image: NodeID) {
        lastNumber += 1
        pairs[image] = Pair(current: ImageRequest(number: lastNumber, url: request.url, state: request.state), pending: nil)
    }

    mutating func track(_ fetch: Task<Void, Never>, of image: NodeID) {
        fetches[image] = fetch
    }

    // HTML §4.8.4.3.5 "abort the image request"
    private mutating func abort(_ image: NodeID) {
        fetches.removeValue(forKey: image)?.cancel()
    }

    func abortAll() {
        for fetch: Task<Void, Never> in fetches.values { fetch.cancel() }
    }

    mutating func forget(_ image: NodeID) {
        abort(image)
        pairs[image] = nil
    }
}
