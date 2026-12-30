// MARK: - NavigationSource

// HTML §7.4.2.2 "navigate": who starts a navigation. The initiator decides which cookies go along,
// and the origin what `Sec-Fetch-Site` says.
struct NavigationSource: Sendable {
    static let user: NavigationSource = NavigationSource(initiator: .user, origin: nil)
    static let unknown: NavigationSource = NavigationSource(initiator: .page(nil), origin: nil)

    let initiator: RequestInitiator
    let origin: DocumentOrigin?

    func request(payload: String? = nil) -> RequestContent {
        var content: RequestContent = RequestContent(payload: payload, by: initiator)
        content.modes.origin = origin
        return content
    }
}
