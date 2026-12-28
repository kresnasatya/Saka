import Foundation

@testable import Engine
@testable import TestSupport

// MARK: - FakeSite

final class FakeSite: @unchecked Sendable {
    let url: WebURL = WebURL("https://reuse-\(UUID().uuidString.lowercased()).example/\(UUID().uuidString)")
    private let lock: NSLock = NSLock()
    private var bodies: [String: String] = [:]
    private var counts: [String: Int] = [:]

    var pagePath: String { url.path }

    var source: PageSourceOverride.Source {
        return { [self] (_: String, path: String) in self.serve(path) }
    }

    func reply(_ path: String, with body: String) {
        lock.withLock({ bodies[path] = body })
    }

    func requests(for path: String) -> Int {
        lock.withLock({ counts[path] ?? 0 })
    }

    private func serve(_ path: String) -> (status: Int, headers: [String: String], content: String)? {
        lock.withLock({
            guard let body: String = bodies[path] else { return nil }
            counts[path, default: 0] += 1
            let type: String = path.hasSuffix(".css") ? "text/css" : "text/html"
            return (200, ["content-type": type], body)
        })
    }
}
