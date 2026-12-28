import Foundation

// MARK: - RuntimeScripts

enum RuntimeScripts {
    static let shared: [String] = [
        "globals", "events", "geometry", "matrix", "image-data", "console", "base64", "pair-iterator", "url-search-params", "url", "crypto", "secure-context", "performance", "timers", "string-compilation", "trusted-types", "message-ports",
        "structured-data", "text-encoding", "crypto-algorithms", "crypto-keys", "crypto-key-formats", "subtle-crypto", "abort", "streams", "microtasks", "writable-streams", "stream-pipes", "blob", "file", "form-data", "multipart",
        "performance-entries", "performance-observer", "browser-facts", "requests", "headers", "body", "request", "response", "fetch",
    ]
    static let page: [String] = [
        "nodes", "node-interfaces", "node-lists", "page-events", "resource-timing", "navigator", "runtime", "dom-token-list", "history", "node-edits", "adoption", "mutations", "mutation-observer", "resize-observer", "intersection-observer", "shadow-root", "page-geometry", "media-queries", "screen", "css-style", "node-tree", "canvas", "character-data", "documents", "attributes", "image-element", "forms", "traversal", "ranges", "range-contents", "css-sheets", "mouse-events", "inner-text", "windows", "workers", "page-scope",
    ]
    static let worker: [String] = ["worker-scope", "worker-calls"]
    static let logs: [String] = ["api-call-log", "rejection-log", "missing-api-log", "api-call-log-start"]

    static let workerSource: String = joined(shared + worker)
    private static let plainPageSource: String = joined(shared + page)

    static func pageSource(logs: Set<RuntimeLog>) -> String {
        if logs.isEmpty { return plainPageSource }
        var after: [String] = []
        if logs.contains(.rejections) { after.append("rejection-log") }
        if logs.contains(.missingAPIs) { after.append("missing-api-log") }
        if logs.contains(.calls) { after.append("api-call-log-start") }
        return joined((logs.contains(.calls) ? ["api-call-log"] : []) + shared + page + after)
    }

    private static func joined(_ names: [String]) -> String {
        return names.map({ source(of: $0) }).joined(separator: "\n") + "\nreturn __scope;"
    }

    private static let sources: [String: String] = Dictionary(
        uniqueKeysWithValues: (shared + page + worker + logs).map({ (name: String) -> (String, String) in (name, read(name)) })
    )

    static func source(of name: String) -> String {
        guard let source: String = sources[name] else { fatalError("\(name).js is not listed in RuntimeScripts") }
        return source
    }

    private static func read(_ name: String) -> String {
        guard let url: URL = EngineResources.bundle.url(forResource: name, withExtension: "js"),
            let source: String = try? String(contentsOf: url, encoding: .utf8)
        else { fatalError("\(name).js not found in bundle") }
        return source
    }
}

// MARK: - RuntimeLog

enum RuntimeLog {
    case rejections
    case missingAPIs
    case calls
}
