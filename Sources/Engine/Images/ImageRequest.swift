// MARK: - ImageRequest

// HTML §4.8.4.3 "image request": Saka knows a request by its number, so a late answer to an older one is dropped.
struct ImageRequest: Sendable {
    enum State: Sendable {
        case loading
        case waitingToBeNear
        case complete
        case broken

        var isFinished: Bool { self == .complete || self == .broken }
    }

    let number: Int
    let url: WebURL?
    var state: State
}
