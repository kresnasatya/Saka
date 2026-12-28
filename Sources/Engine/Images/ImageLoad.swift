// MARK: - ImageLoad

struct ImageLoad: Sendable {
    let element: NodeID
    let request: ImageRequest
    let referrer: WebURL?
    let initiator: RequestInitiator
}
