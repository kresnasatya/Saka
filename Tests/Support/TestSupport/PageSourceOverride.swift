import Foundation

@testable import Engine

@MainActor
enum PageSourceOverride {
    typealias Source = @Sendable (_ scheme: String, _ path: String) async -> (
        status: Int, headers: [String: String], content: String
    )?

    @TaskLocal private static var current: PageSource? = nil

    static func with<T>(_ source: @escaping Source, _ body: () async throws -> T) async rethrows -> T {
        let page: PageSource = { (address: WebURL) in
            guard address.host.hasSuffix(".example") else { return nil }
            return await source(address.scheme, address.path)
        }
        return try await $current.withValue(page, operation: body)
    }

    static func browser(tracePath: String? = nil) -> Browser {
        let browser: Browser = Browser(tracePath: tracePath)
        browser.services.pageSource = current
        return browser
    }

    static var pageSource: PageSource? { current }
}
