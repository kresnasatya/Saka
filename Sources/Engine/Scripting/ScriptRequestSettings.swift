// MARK: - ScriptRequestSettings

// HTML §8.1.3.2 "environment settings object"
struct ScriptRequestSettings {
    let address: WebURL?
    let origin: DocumentOrigin
    let policy: ContentSecurityPolicyList
    let referrerPolicy: ReferrerPolicy
    let initiator: RequestInitiator
    let pageSource: PageSource?

    // File API §8.3.2: a blob can only be fetched from the storage partition that made its address.
    // Saka uses the origin for that.
    func allows(_ url: WebURL) -> Bool {
        let isOwnBlob: Bool = url.blobEntry.map({ $0.origin.isSameOrigin(as: origin) }) ?? true
        return isOwnBlob && policy.allows(url, for: .connect)
    }
}
