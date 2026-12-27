import Foundation

// MARK: - ScriptRequestBridge

final class ScriptRequestBridge {
    typealias Page = (frame: Frame, script: NodeID?)

    private let page: @MainActor () -> Page?
    private let deliver: @MainActor (Int, [String: String]) -> Void
    private var drafts: [Int: RequestDraft] = [:]
    private var running: [Int: Task<Void, Never>] = [:]

    init(page: @escaping @MainActor () -> Page?, deliver: @escaping @MainActor (Int, [String: String]) -> Void) {
        self.page = page
        self.deliver = deliver
    }

    deinit {
        for task in running.values { task.cancel() }
    }

    func register(on engine: any ScriptEngine) {
        registerChecks(on: engine)
        registerDrafts(on: engine)
        registerOptions(on: engine)

        engine.define("_requestSend", {
            [self] (id: Int, withCredentials: Bool) -> Void in
            MainActor.assumeIsolated({
                if withCredentials { drafts[id]?.credentials = "include" }
                start(id, for: .xmlHttpRequest)
            })
        })

        engine.define("_fetchSend", {
            [self] (id: Int) -> Void in
            MainActor.assumeIsolated({ start(id, for: .fetch) })
        })

        engine.define("_requestSendSync", {
            [self] (id: Int, withCredentials: Bool) -> [String: String] in
            if withCredentials { drafts[id]?.credentials = "include" }
            guard let request: ScriptRequest = MainActor.assumeIsolated({ prepare(id) }) else { return [:] }
            let client: ScriptRequestClient = .xmlHttpRequest
            let timer: ResourceTimer? = client.timer(for: request)
            let response: ScriptResponse? = BlockingCall.run({ try await request.send(timer: timer) })
            MainActor.assumeIsolated({ page()?.frame.report(timer) })
            return response.map({ client.fields(of: $0, to: request) }) ?? [:]
        })

        engine.define("_requestCancel", {
            [self] (id: Int) -> Void in
            drafts.removeValue(forKey: id)
            running.removeValue(forKey: id)?.cancel()
        })
    }

    // XMLHttpRequest §3.5.1 and §3.5.2, Fetch §2.2.2
    private func registerChecks(on engine: any ScriptEngine) {
        engine.define("_requestMethod", {
            (name: String) -> [String: String] in
            guard HTTPMethod.isToken(name) else { return ["error": "SyntaxError"] }
            guard !HTTPMethod.isForbidden(name) else { return ["error": "SecurityError"] }
            return ["method": HTTPMethod.normalized(name)]
        })

        engine.define("_isRequestHeader", {
            (name: String, value: String) -> Bool in
            RequestHeaderRules.isValid(name, value)
        })

        engine.define("_isForbiddenHeader", {
            (name: String, value: String) -> Bool in
            RequestHeaderRules.isForbidden(name, value)
        })

        engine.define("_isSafelistedHeader", {
            (name: String, value: String) -> Bool in
            RequestHeaderRules.isSafelisted(name, value)
        })
    }

    private func registerDrafts(on engine: any ScriptEngine) {
        engine.define("_requestOpen", {
            [self] (id: Int, method: String, address: String) -> Void in
            guard HTTPMethod.isToken(method), !HTTPMethod.isForbidden(method) else { return }
            drafts[id] = RequestDraft(method: method, url: WebURL(address))
        })

        engine.define("_requestHeader", {
            [self] (id: Int, name: String, value: String) -> Void in
            guard RequestHeaderRules.isValid(name, value), !RequestHeaderRules.isForbidden(name, value),
                let old: HTTPHeaders = drafts[id]?.headers
            else { return }
            drafts[id]?.headers[name] = old[name].map({ $0 + ", " + value }) ?? value
        })

        engine.define("_requestText", {
            [self] (id: Int, text: String) -> Void in
            drafts[id]?.body = Data(text.utf8)
        })

        engine.define("_requestBytes", {
            [self] (id: Int, bytes: String) -> Void in
            drafts[id]?.body = Data(base64Encoded: bytes)
        })
    }

    private func registerOptions(on engine: any ScriptEngine) {
        engine.define("_requestModes", {
            [self] (id: Int, mode: String, redirect: String, credentials: String) -> Void in
            guard let mode: RequestMode = RequestMode(rawValue: mode), let redirect: RedirectMode = RedirectMode(rawValue: redirect) else { return }
            drafts[id]?.mode = mode
            drafts[id]?.redirect = redirect
            drafts[id]?.credentials = credentials
        })

        engine.define("_requestReferrer", {
            [self] (id: Int, referrer: String, policy: String) -> Void in
            drafts[id]?.referrer = referrer
            drafts[id]?.referrerPolicy = ReferrerPolicy(rawValue: policy)
        })

        engine.define("_requestIntegrity", {
            [self] (id: Int, metadata: String) -> Void in
            drafts[id]?.integrity = IntegrityMetadata(metadata)
        })
    }

    @MainActor
    private func prepare(_ id: Int) -> ScriptRequest? {
        guard let draft: RequestDraft = drafts.removeValue(forKey: id), let (frame, script): Page = page() else { return nil }
        let pageURL: WebURL = frame.origin.address ?? WebURL("about:blank")
        guard frame.allowedRequest(draft.url, for: .connect, by: script) else {
            print("Blocked request to", draft.url.toString(), "due to CSP")
            return nil
        }
        let content: RequestContent = RequestContent(
            method: draft.method,
            headers: draft.headers,
            body: draft.method == "GET" || draft.method == "HEAD" ? nil : draft.body,
            modes: draft.modes(on: pageURL)
        )
        return ScriptRequest(url: draft.url, page: pageURL, referrer: draft.referrer(from: frame), content: content, integrity: draft.integrity)
    }

    @MainActor
    private func start(_ id: Int, for client: ScriptRequestClient) {
        let request: ScriptRequest? = prepare(id)
        running[id]?.cancel()
        running[id] = Task { @MainActor [weak self] in
            let timer: ResourceTimer? = request.flatMap({ client.timer(for: $0) })
            let response: ScriptResponse? = try? await request?.send(timer: timer)
            guard !Task.isCancelled, let self else { return }
            page()?.frame.report(timer)
            running.removeValue(forKey: id)
            guard let request, let response else { return deliver(id, [:]) }
            deliver(id, client.fields(of: response, to: request))
        }
    }
}

// MARK: - ScriptRequestClient

private enum ScriptRequestClient: String {
    case xmlHttpRequest = "xmlhttprequest"
    case fetch

    func timer(for request: ScriptRequest) -> ResourceTimer? {
        return ResourceTimer.make(for: request.url, initiator: rawValue, isCORS: request.content.modes.access == .cors)
    }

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

    func modes(on page: WebURL) -> RequestModes {
        let allowed: CredentialsMode = credentials == "include" ? .include : credentials == "omit" ? .omit : .sameOrigin(as: page)
        return RequestModes(credentials: allowed, access: mode, redirect: redirect)
    }

    // Referrer Policy §8.3 "determine request's referrer"
    @MainActor
    func referrer(from frame: Frame) -> WebURL? {
        if referrer.isEmpty { return nil }
        let chosen: WebURL = WebURL(referrer)
        guard referrer != "about:client", frame.origin.isOrigin(of: chosen) else { return frame.effectiveReferrer(for: url, policy: referrerPolicy) }
        return (referrerPolicy ?? frame.referrerPolicy).referrer(from: chosen, to: url)
    }
}
