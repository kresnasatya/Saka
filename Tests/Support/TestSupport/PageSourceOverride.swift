import Foundation

@testable import Engine

@MainActor
enum PageSourceOverride {
    typealias Source = @Sendable (_ scheme: String, _ path: String) async -> (
        status: Int, headers: [String: String], content: String
    )?

    private static var isTaken: Bool = false

    static func with<T>(_ source: @escaping Source, _ body: () async throws -> T) async rethrows -> T {
        while isTaken {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        isTaken = true
        let original: (@Sendable (WebURL) async -> (status: Int, headers: [String: String], content: String)?)? = BrowserTab.pageSource
        BrowserTab.pageSource = { (address: WebURL) in
            guard address.host.hasSuffix(".example") else { return nil }
            return await source(address.scheme, address.path)
        }
        defer {
            BrowserTab.pageSource = original
            isTaken = false
        }
        return try await body()
    }
}
