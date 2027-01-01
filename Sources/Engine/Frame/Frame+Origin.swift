// MARK: - Frame origin

extension Frame {
    var sandbox: SandboxFlags { state.document.resources.network.sandbox }
    var securityPolicy: ContentSecurityPolicyList { state.document.resources.network.contentSecurityPolicy.list(for: nil) }

    // HTML §7.3.2.1 "determine the origin": a sandboxed document gets an origin of its own, and
    // about:blank has the origin of the page that made the frame.
    var origin: DocumentOrigin {
        guard let url: WebURL, !sandbox.contains(.origin) else { return .opaque(owner: dom.id) }
        if url.scheme == "about", let parentFrame: Frame { return parentFrame.origin }
        let hasAddress: Bool = ["http", "https", "file"].contains(url.scheme)
        return DocumentOrigin(address: hasAddress ? url : nil, owner: dom.id)
    }

    // HTML §2.4.3 "fallback base URL"
    var baseURL: WebURL! {
        guard url?.scheme == "about", let parentFrame: Frame else { return url }
        return parentFrame.baseURL
    }

    // draft-ietf-httpbis-rfc6265bis-22 §5.2.1: the site of the address bar, if every page from there
    // to this one is of that site.
    var siteForCookies: Site? {
        guard let top: Site = topSite else { return nil }
        let isWithin: Bool = sequence(first: self, next: { $0.parentFrame }).allSatisfy({ (frame: Frame) -> Bool in
            frame.baseURL.map({ Site($0) }) == top
        })
        return isWithin ? top : nil
    }

    var initiator: RequestInitiator {
        if let site: Site = siteForCookies { return .page(site) }
        return topSite.map({ .embedded(in: $0) }) ?? .page(nil)
    }

    var navigationSource: NavigationSource { NavigationSource(initiator: initiator, origin: origin) }

    func request(for destination: RequestDestination) -> RequestContent {
        var content: RequestContent = .get(destination, by: initiator, from: origin)
        content.modes.pageSource = tab?.services.pageSource
        return content
    }

    private var topSite: Site? { tab?.rootFrame.baseURL.map({ Site($0) }) }

    // HTML §7.1.5: a frame inside a sandboxed frame has the same restrictions.
    var sandboxFromContainer: SandboxFlags {
        guard let parentFrame: Frame, let element: NodeID = links.element else { return [] }
        return parentFrame.sandbox.union(SandboxFlags(attribute: parentFrame.dom.attribute("sandbox", of: element)))
    }
}
