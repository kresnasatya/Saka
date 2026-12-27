import Foundation

// MARK: - RuntimeScripts

enum RuntimeScripts {
    static let shared: [String] = [
        "globals", "events", "geometry", "console", "base64", "pair-iterator", "url-search-params", "url", "crypto", "performance", "timers", "string-compilation", "message-ports",
        "structured-data", "text-encoding", "abort", "streams", "writable-streams", "stream-pipes", "blob",
        "performance-entries", "performance-observer", "browser-facts",
    ]
    static let page: [String] = [
        "requests", "headers", "body", "request", "response", "fetch", "nodes", "node-interfaces", "node-lists", "page-events", "resource-timing", "navigator", "runtime", "node-edits", "shadow-root", "page-geometry", "screen", "css-style", "node-tree", "attributes", "forms", "traversal", "css-sheets", "mouse-events", "inner-text", "windows", "workers",
    ]
    static let worker: [String] = ["worker-scope"]

    static func source(of name: String) -> String {
        guard let url: URL = EngineResources.bundle.url(forResource: name, withExtension: "js"),
            let source: String = try? String(contentsOf: url, encoding: .utf8)
        else { fatalError("\(name).js not found in bundle") }
        return source
    }
}
