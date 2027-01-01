// MARK: - WorkerSettings

// HTML §10.2.6.2
struct WorkerSettings: Sendable {
    let address: WebURL
    let name: String
    let origin: DocumentOrigin
    let policy: ContentSecurityPolicyList
    let referrerPolicy: ReferrerPolicy
    let initiator: RequestInitiator
    let pageSource: PageSource?
}
