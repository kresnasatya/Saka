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

        engine.define("_requestSend", {
            [self] (id: Int, withCredentials: Bool) -> Void in
            MainActor.assumeIsolated({ start(id, prepare(id, withCredentials: withCredentials)) })
        })

        engine.define("_requestSendSync", {
            [self] (id: Int, withCredentials: Bool) -> [String: String] in
            guard let request: ScriptRequest = MainActor.assumeIsolated({ prepare(id, withCredentials: withCredentials) }),
                case let timer: ResourceTimer? = ResourceTimer.make(for: request.url, initiator: "xmlhttprequest")
            else { return [:] }
            let response: ScriptResponse? = BlockingCall.run({ try await request.send(timer: timer) })
            MainActor.assumeIsolated({ page()?.frame.report(timer) })
            return response.map(Self.fields) ?? [:]
        })

        engine.define("_requestCancel", {
            [self] (id: Int) -> Void in
            drafts.removeValue(forKey: id)
            running.removeValue(forKey: id)?.cancel()
        })
    }

    // XMLHttpRequest §3.5.1 and §3.5.2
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
    }

    private func registerDrafts(on engine: any ScriptEngine) {
        engine.define("_requestOpen", {
            [self] (id: Int, method: String, address: String) -> Void in
            guard HTTPMethod.isToken(method), !HTTPMethod.isForbidden(method) else { return }
            drafts[id] = RequestDraft(method: method, url: WebURL(address), headers: HTTPHeaders())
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

    @MainActor
    private func prepare(_ id: Int, withCredentials: Bool) -> ScriptRequest? {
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
            credentials: withCredentials ? .include : .sameOrigin(as: pageURL)
        )
        return ScriptRequest(url: draft.url, page: pageURL, referrer: frame.effectiveReferrer(for: draft.url), content: content)
    }

    @MainActor
    private func start(_ id: Int, _ request: ScriptRequest?) {
        running[id]?.cancel()
        running[id] = Task { @MainActor [weak self] in
            let timer: ResourceTimer? = request.flatMap({ ResourceTimer.make(for: $0.url, initiator: "xmlhttprequest") })
            let response: ScriptResponse? = try? await request?.send(timer: timer)
            guard !Task.isCancelled, let self else { return }
            page()?.frame.report(timer)
            running.removeValue(forKey: id)
            deliver(id, response.map(Self.fields) ?? [:])
        }
    }

    private static func fields(of response: ScriptResponse) -> [String: String] {
        let address: String = String(response.url.toString().prefix(while: { $0 != "#" }))
        let headers: String = response.headers
            .sorted(by: { $0.key < $1.key })
            .map({ (name: String, value: String) -> String in "\(name): \(value)\r\n" })
            .joined()
        return ["url": address, "status": String(response.status), "headers": headers, "body": response.body]
    }
}

// MARK: - RequestDraft

private struct RequestDraft {
    let method: String
    let url: WebURL
    var headers: HTTPHeaders
    var body: Data? = nil
}
