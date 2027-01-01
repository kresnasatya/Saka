import Foundation

// MARK: - ScriptRequestBridge

final class ScriptRequestBridge: @unchecked Sendable {
    private weak var host: (any ScriptRequestHost)?
    private var drafts: [Int: RequestDraft] = [:]
    private var running: [Int: PageWork] = [:]

    init(host: any ScriptRequestHost) {
        self.host = host
    }

    deinit {
        for work: PageWork in running.values { work.cancel() }
    }

    func register(on functions: any ScriptFunctions) {
        registerChecks(on: functions)
        registerDrafts(on: functions)
        registerOptions(on: functions)

        functions.define("_requestSend", {
            [self] (id: Int, withCredentials: Bool) -> Void in
            if withCredentials { drafts[id]?.credentials = "include" }
            start(id, for: .xmlHttpRequest)
        })

        functions.define("_fetchSend", {
            [self] (id: Int) -> Void in
            start(id, for: .fetch)
        })

        functions.define("_requestSendSync", {
            [self] (id: Int, withCredentials: Bool) -> [String: String] in
            if withCredentials { drafts[id]?.credentials = "include" }
            guard let (request, origin): Prepared = prepare(id) else { return [:] }
            let client: ScriptRequestClient = .xmlHttpRequest
            let timer: ResourceTimer? = timer(for: request, by: client)
            let response: ScriptResponse? = BlockingCall.run({ try await request.send(timer: timer) })
            report(timer, to: origin)
            return response.map({ client.fields(of: $0, to: request) }) ?? [:]
        })

        functions.define("_requestCancel", {
            [self] (id: Int) -> Void in
            drafts.removeValue(forKey: id)
            running.removeValue(forKey: id)?.cancel()
        })
    }

    // XMLHttpRequest §3.5.1 and §3.5.2, Fetch §2.2.2
    private func registerChecks(on functions: any ScriptFunctions) {
        functions.define("_requestMethod", {
            (name: String) -> [String: String] in
            guard HTTPMethod.isToken(name) else { return ["error": "SyntaxError"] }
            guard !HTTPMethod.isForbidden(name) else { return ["error": "SecurityError"] }
            return ["method": HTTPMethod.normalized(name)]
        })

        functions.define("_isRequestHeader", {
            (name: String, value: String) -> Bool in
            RequestHeaderRules.isValid(name, value)
        })

        functions.define("_isForbiddenHeader", {
            (name: String, value: String) -> Bool in
            RequestHeaderRules.isForbidden(name, value)
        })

        functions.define("_isSafelistedHeader", {
            (name: String, value: String) -> Bool in
            RequestHeaderRules.isSafelisted(name, value)
        })
    }

    private func registerDrafts(on functions: any ScriptFunctions) {
        functions.define("_requestOpen", {
            [self] (id: Int, method: String, address: String) -> Void in
            guard HTTPMethod.isToken(method), !HTTPMethod.isForbidden(method) else { return }
            drafts[id] = RequestDraft(method: method, url: WebURL(address))
        })

        functions.define("_requestHeader", {
            [self] (id: Int, name: String, value: String) -> Void in
            guard RequestHeaderRules.isValid(name, value), !RequestHeaderRules.isForbidden(name, value),
                let old: HTTPHeaders = drafts[id]?.headers
            else { return }
            drafts[id]?.headers[name] = old[name].map({ $0 + ", " + value }) ?? value
        })

        functions.define("_requestText", {
            [self] (id: Int, text: String) -> Void in
            drafts[id]?.body = Data(text.utf8)
        })

        functions.define("_requestBytes", {
            [self] (id: Int, bytes: String) -> Void in
            drafts[id]?.body = Data(base64Encoded: bytes)
        })
    }

    private func registerOptions(on functions: any ScriptFunctions) {
        functions.define("_requestModes", {
            [self] (id: Int, mode: String, redirect: String, credentials: String) -> Void in
            guard let mode: RequestMode = RequestMode(rawValue: mode), let redirect: RedirectMode = RedirectMode(rawValue: redirect) else { return }
            drafts[id]?.mode = mode
            drafts[id]?.redirect = redirect
            drafts[id]?.credentials = credentials
        })

        functions.define("_requestReferrer", {
            [self] (id: Int, referrer: String, policy: String) -> Void in
            drafts[id]?.referrer = referrer
            drafts[id]?.referrerPolicy = ReferrerPolicy(rawValue: policy)
        })

        functions.define("_requestIntegrity", {
            [self] (id: Int, metadata: String) -> Void in
            drafts[id]?.integrity = IntegrityMetadata(metadata)
        })
    }

    private typealias Prepared = (request: ScriptRequest, origin: DocumentOrigin)

    private func prepare(_ id: Int) -> Prepared? {
        guard let draft: RequestDraft = drafts.removeValue(forKey: id), let settings: ScriptRequestSettings = host?.requestSettings else { return nil }
        let page: WebURL = settings.origin.address ?? WebURL("about:blank")
        guard settings.allows(draft.url) else {
            print("Blocked request to", draft.url.toString(), "due to CSP")
            return nil
        }
        let content: RequestContent = RequestContent(
            method: draft.method,
            headers: draft.headers,
            body: draft.method == "GET" || draft.method == "HEAD" ? nil : draft.body,
            modes: draft.modes(on: page, from: settings)
        )
        return (ScriptRequest(url: draft.url, page: page, referrer: draft.referrer(from: settings), content: content, integrity: draft.integrity), settings.origin)
    }

    private func start(_ id: Int, for client: ScriptRequestClient) {
        guard let (request, origin): Prepared = prepare(id) else {
            running[id] = host?.fetchRequest({ () -> [String: String] in [:] }, then: { [weak self] (fields: [String: String]) -> Void in
                self?.finish(id, fields)
            })
            return
        }
        let timer: ResourceTimer? = timer(for: request, by: client)
        running[id] = host?.fetchRequest({ () async -> [String: String] in
            let response: ScriptResponse? = try? await request.send(timer: timer)
            return response.map({ client.fields(of: $0, to: request) }) ?? [:]
        }, then: { [weak self] (fields: [String: String]) -> Void in
            self?.finish(id, fields, (timer, origin))
        })
    }

    private func finish(_ id: Int, _ fields: [String: String], _ timing: (timer: ResourceTimer?, origin: DocumentOrigin)? = nil) {
        guard running.removeValue(forKey: id) != nil else { return }
        if let timing { report(timing.timer, to: timing.origin) }
        host?.finishRequest("finishRequest", id, fields)
    }

    // MARK: - Timing

    private func timer(for request: ScriptRequest, by client: ScriptRequestClient) -> ResourceTimer? {
        guard host?.resourceTimeline != nil else { return nil }
        return ResourceTimer.make(for: request.url, initiator: client.rawValue, isCORS: request.content.modes.access == .cors)
    }

    private func report(_ timer: ResourceTimer?, to origin: DocumentOrigin) {
        guard let timer: ResourceTimer else { return }
        host?.resourceTimeline?.addResource(timer.finish(for: origin))
    }
}

// MARK: - ScriptRequestClient

private enum ScriptRequestClient: String {
    case xmlHttpRequest = "xmlhttprequest"
    case fetch

    func fields(of response: ScriptResponse, to request: ScriptRequest) -> [String: String] {
        let shared: [String: String] = ["url": response.address, "status": String(response.status), "headers": response.headerLines]
        switch self {
        case .xmlHttpRequest:
            return shared.merging(["body": String(decoding: response.body, as: UTF8.self)], uniquingKeysWith: { $1 })
        case .fetch:
            let isRedirected: Bool = response.address != request.url.toString().prefix(while: { $0 != "#" })
            return shared.merging(
                ["bytes": response.body.base64EncodedString(), "type": response.kind.rawValue, "redirected": isRedirected ? "yes" : ""], uniquingKeysWith: { $1 }
            )
        }
    }
}

// MARK: - RequestDraft

// Fetch §2.2.5 "request"
private struct RequestDraft {
    let method: String
    let url: WebURL
    var headers: HTTPHeaders = HTTPHeaders()
    var body: Data? = nil
    var mode: RequestMode = .cors
    var redirect: RedirectMode = .follow
    var credentials: String = "same-origin"
    var referrer: String = "about:client"
    var referrerPolicy: ReferrerPolicy? = nil
    var integrity: IntegrityMetadata = IntegrityMetadata("")

    func modes(on page: WebURL, from settings: ScriptRequestSettings) -> RequestModes {
        let allowed: CredentialsMode = credentials == "include" ? .include : credentials == "omit" ? .omit : .sameOrigin(as: page)
        return RequestModes(credentials: allowed, initiator: settings.initiator, access: mode, redirect: redirect, origin: settings.origin, pageSource: settings.pageSource)
    }

    // Referrer Policy §8.3 "determine request's referrer"
    func referrer(from settings: ScriptRequestSettings) -> WebURL? {
        guard !referrer.isEmpty else { return nil }
        let chosen: WebURL = WebURL(referrer)
        let source: WebURL? = referrer != "about:client" && settings.origin.isOrigin(of: chosen) ? chosen : settings.address
        return source.flatMap({ (referrerPolicy ?? settings.referrerPolicy).referrer(from: $0, to: url) })
    }
}
