// MARK: - RequestModes

// Fetch §2.2.5
struct RequestModes: Sendable {
    let credentials: CredentialsMode
    var access: RequestMode = .cors
    var redirect: RedirectMode = .follow
}
