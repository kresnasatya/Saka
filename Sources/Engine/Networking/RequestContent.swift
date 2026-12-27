import Foundation

// MARK: - RequestContent

struct RequestContent: Sendable {
    let method: String
    var headers: HTTPHeaders
    let body: Data?
    let modes: RequestModes

    var credentials: CredentialsMode { modes.credentials }

    static let get: RequestContent = RequestContent(payload: nil)

    init(method: String, headers: HTTPHeaders, body: Data?, credentials: CredentialsMode) {
        self.init(method: method, headers: headers, body: body, modes: RequestModes(credentials: credentials))
    }

    init(method: String, headers: HTTPHeaders, body: Data?, modes: RequestModes) {
        self.method = method
        self.headers = headers
        self.body = body
        self.modes = modes
    }

    init(payload: String?) {
        self.init(method: payload == nil ? "GET" : "POST", headers: HTTPHeaders(), body: payload.map({ Data($0.utf8) }), credentials: .include)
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
