// MARK: - HTTPTransport

package typealias HTTPRedirectHandler = @Sendable (HTTPRedirect) async -> HTTPRequest?

package protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest, onRedirect: @escaping HTTPRedirectHandler) async throws -> HTTPResponse
}
