import Foundation

// MARK: - RequestContent

struct RequestContent: Sendable {
    let method: String
    var headers: HTTPHeaders
    let body: Data?
    var modes: RequestModes

    var credentials: CredentialsMode { modes.credentials }

    static func get(by initiator: RequestInitiator) -> RequestContent {
        return RequestContent(payload: nil, by: initiator)
    }

    static func get(_ destination: RequestDestination, by initiator: RequestInitiator, from origin: DocumentOrigin) -> RequestContent {
        let modes: RequestModes = RequestModes(
            credentials: .include, initiator: initiator, access: destination.mode, origin: origin, destination: destination
        )
        return RequestContent(method: "GET", headers: HTTPHeaders(), body: nil, modes: modes)
    }

    init(method: String, headers: HTTPHeaders, body: Data?, modes: RequestModes) {
        self.method = method
        self.headers = headers
        self.body = body
        self.modes = modes
    }

    init(payload: String?, by initiator: RequestInitiator) {
        self.init(
            method: payload == nil ? "GET" : "POST", headers: HTTPHeaders(), body: payload.map({ Data($0.utf8) }),
            modes: RequestModes(credentials: .include, initiator: initiator)
        )
    }

    // HTML §7.4.5 "create navigation params by fetching"
    func navigating(to destination: RequestDestination) -> RequestContent {
        var content: RequestContent = self
        if destination == .document { content.modes.initiator = modes.initiator.openingTopPage }
        content.modes.access = destination.mode
        content.modes.destination = destination
        return content
    }

    var isCacheable: Bool {
        return method == "GET" && headers.values.isEmpty
    }

    // MARK: - Asking another origin first

    var isPreflight: Bool {
        return headers["Access-Control-Request-Method"] != nil
    }

    var needsPreflight: Bool {
        return !HTTPMethod.isSafelisted(method) || !unsafeHeaderNames.isEmpty
    }

    // Fetch §2.2.2 "CORS-unsafe request-header names". Saka skips the forbidden names, which only
    // the browser itself can set.
    var unsafeHeaderNames: [String] {
        return headers.values
            .filter({ (name: String, value: String) -> Bool in
                !RequestHeaderRules.isForbidden(name, value) && !RequestHeaderRules.isSafelisted(name, value)
            })
            .map({ (name: String, _: String) -> String in name.lowercased() })
            .sorted()
    }
}
