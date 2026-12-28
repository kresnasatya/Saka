import Foundation

// MARK: - CookieJar

/// Cookies by site, each site keeping the cookies of all its hosts in the order
/// they were first set (RFC 6265 §5.4 step 2 lists longer paths first and, among
/// equal paths, older cookies first).
actor CookieJar {
    static let shared: CookieJar = CookieJar()

    private var storage: [String: [Cookie]] = [:]

    func receive(_ setCookie: String, from url: WebURL, by initiator: RequestInitiator, now: Date = Date()) {
        let status: SameSiteStatus = initiator.status(of: url)
        for part in Cookie.unfold(setCookie) {
            guard let cookie: Cookie = Cookie(part, from: url, now: now), cookie.sameSite.allowsStoring(status) else { continue }
            store(cookie, from: url)
        }
    }

    /// `document.cookie = ...` on the page at `url`: one cookie, which may not
    /// touch HttpOnly ones. RFC 6265 §5.3 steps 10 and 11.2: a script can
    /// neither create an HttpOnly cookie nor replace one.
    func receiveFromScript(_ cookieString: String, page url: WebURL, by initiator: RequestInitiator) {
        guard let cookie: Cookie = Cookie(cookieString, from: url), !cookie.isHTTPOnly, cookie.sameSite.allowsStoring(initiator.status(of: url)) else { return }
        if live(for: Site.domain(of: url.host)).contains(where: { $0.isHTTPOnly && cookie.replaces($0) }) { return }
        store(cookie, from: url)
    }

    func header(for url: WebURL, method: String, by initiator: RequestInitiator, now: Date = Date()) -> String? {
        let status: SameSiteStatus = initiator.status(of: url)
        let sendable: [Cookie] = visible(at: url).filter({ $0.sameSite.allowsSending(status, method: method, isNew: $0.isNew(at: now)) })
        return sendable.isEmpty ? nil : sendable.map(\.pair).joined(separator: "; ")
    }

    func scriptCookies(for url: WebURL, by initiator: RequestInitiator) -> String {
        let status: SameSiteStatus = initiator.status(of: url)
        return visible(at: url)
            .filter({ !$0.isHTTPOnly && $0.sameSite.allowsSending(status, method: "GET", isNew: false) })
            .map(\.pair)
            .joined(separator: "; ")
    }

    // RFC 6265 §5.3 step 11: a cookie replaces the one with the same name, domain
    // and path and keeps its place in the order. Saka keeps its creation time only
    // for the same value, so that a login that starts again counts as new.
    // draft-ietf-httpbis-rfc6265bis-22 §5.7 steps 13 and 16: from an address
    // that is not secure, a cookie can neither be Secure nor take the place
    // of a Secure one on its path or below it, also from another subdomain, so
    // an http page cannot plant or hide a cookie the https site relies on.
    // Step 19: a cookie for other sites has to be Secure. Steps 20 and 21: a
    // prefixed name must keep what its prefix promises.
    private func store(_ cookie: Cookie, from url: WebURL) {
        guard cookie.keepsNamePrefixPromise, cookie.sameSite != .none || cookie.isSecure else { return }
        let site: String = Site.domain(of: url.host)
        var cookies: [Cookie] = live(for: site)
        if !Self.isSecure(url) {
            guard !cookie.isSecure else { return }
            let hidesSecureOne: Bool = cookies.contains(where: {
                $0.isSecure && $0.name == cookie.name && $0.domain.overlaps(cookie.domain) && $0.path.covers(cookie.path)
            })
            if hidesSecureOne { return }
        }
        if let index: Int = cookies.firstIndex(where: { cookie.replaces($0) }) {
            let old: Cookie = cookies[index]
            cookies[index] = cookie
            if old.value == cookie.value { cookies[index].created = old.created }
        } else {
            cookies.append(cookie)
        }
        storage[site] = cookies
    }

    // RFC 6265 §5.4 steps 1 and 2: a cookie is sent only to addresses its domain and path match,
    // and a Secure one only when the request's scheme is secure. Longer paths come first.
    // `document.cookie` applies the same rules to the page's address.
    private func visible(at url: WebURL) -> [Cookie] {
        let isSecureScheme: Bool = Self.isSecure(url)
        return live(for: Site.domain(of: url.host))
            .filter({ (isSecureScheme || !$0.isSecure) && $0.domain.covers(url) && $0.path.covers(url) })
            .sorted(by: { $0.path.text.utf8.count > $1.path.text.utf8.count })
    }

    private static func isSecure(_ url: WebURL) -> Bool {
        url.scheme == "https"
    }

    private func live(for site: String, now: Date = Date()) -> [Cookie] {
        let cookies: [Cookie] = (storage[site] ?? []).filter({ !$0.isExpired(at: now) })
        storage[site] = cookies.isEmpty ? nil : cookies
        return cookies
    }
}
