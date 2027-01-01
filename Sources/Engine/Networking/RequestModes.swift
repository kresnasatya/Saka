// MARK: - RequestModes

// Fetch §2.2.5
struct RequestModes: Sendable {
    let credentials: CredentialsMode
    var initiator: RequestInitiator
    var access: RequestMode = .cors
    var redirect: RedirectMode = .follow
    var origin: DocumentOrigin? = nil
    var destination: RequestDestination = .empty
    var pageSource: PageSource? = nil
}
