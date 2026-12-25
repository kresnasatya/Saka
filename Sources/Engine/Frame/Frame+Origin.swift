// MARK: - Frame origin

extension Frame {
    var sandbox: SandboxFlags { state.document.resources.network.sandbox }
    var securityPolicy: ContentSecurityPolicyList { state.document.resources.network.contentSecurityPolicy.list(for: nil) }

    // HTML §7.3.2.1 "determine the origin": a sandboxed document gets an origin of its own, and
    // about:blank has the origin of the page that made the frame.
    var origin: DocumentOrigin {
        guard let url: WebURL, !sandbox.contains(.origin) else { return .opaque(owner: links.id) }
        if url.scheme == "about", let parentFrame: Frame { return parentFrame.origin }
        let hasAddress: Bool = ["http", "https", "file"].contains(url.scheme)
        return DocumentOrigin(address: hasAddress ? url : nil, owner: links.id)
    }

    // HTML §2.4.3 "fallback base URL"
    var baseURL: WebURL! {
        guard url?.scheme == "about", let parentFrame: Frame else { return url }
        return parentFrame.baseURL
    }

    // HTML §7.1.5: a frame inside a sandboxed frame has the same restrictions.
    var sandboxFromContainer: SandboxFlags {
        guard let parentFrame: Frame, let element: NodeID = links.element else { return [] }
        return parentFrame.sandbox.union(SandboxFlags(attribute: parentFrame.dom.attribute("sandbox", of: element)))
    }
}
