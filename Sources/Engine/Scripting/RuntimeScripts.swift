import Foundation

// MARK: - RuntimeScripts

enum RuntimeScripts {
    static let shared: [String] = [
        "globals", "proxies", "native-source", "error-stacks", "dom-exception", "events", "geometry", "matrix", "image-data", "console", "base64", "pair-iterator", "url-search-params", "url", "crypto", "secure-context", "performance", "timers", "string-compilation", "trusted-types", "message-ports",
        "structured-data", "text-encoding", "crypto-algorithms", "crypto-keys", "crypto-work", "crypto-key-formats", "subtle-crypto", "abort", "streams", "microtasks", "writable-streams", "stream-pipes", "blob", "file", "form-data", "multipart",
        "performance-entries", "performance-observer", "browser-facts", "requests", "headers", "body", "request", "response", "fetch",
    ]
    static let page: [String] = [
        "nodes", "node-interfaces", "node-lists", "page-events", "resource-timing", "navigator", "runtime", "dom-token-list", "history", "node-edits", "adoption", "mutations", "mutation-observer", "resize-observer", "intersection-observer", "shadow-root", "page-geometry", "media-queries", "screen", "screen-orientation", "css-style", "node-tree", "canvas", "character-data", "documents", "document-write", "attributes", "image-element", "video-element", "forms", "text-area", "field-properties", "validation", "select", "traversal", "ranges", "range-contents", "css-sheets", "mouse-events", "keyboard-events", "create-event", "inner-text", "windows", "workers", "page-scope",
    ]
    static let worker: [String] = ["worker-scope", "worker-calls"]
    static let logs: [String] = ["api-call-log", "rejection-log", "missing-api-log", "api-call-log-start"]

    static let workerSource: String = joined(shared + worker)
    private static let lock: NSLock = NSLock()
    private nonisolated(unsafe) static var pageSources: [Set<RuntimeLog>: String] = [:]

    static func pageSource(logs: Set<RuntimeLog>) -> String {
        return lock.withLock({
            if let known: String = pageSources[logs] { return known }
            let source: String = makePageSource(logs: logs)
            pageSources[logs] = source
            return source
        })
    }

    private static func makePageSource(logs: Set<RuntimeLog>) -> String {
        var after: [String] = []
        if logs.contains(.rejections) { after.append("rejection-log") }
        if logs.contains(.missingAPIs) { after.append("missing-api-log") }
        if logs.contains(.calls) { after.append("api-call-log-start") }
        return joined((logs.contains(.calls) ? ["api-call-log"] : []) + shared + page + after)
    }

    private static func joined(_ names: [String]) -> String {
        return marked(nameless(names.map({ source(of: $0) }).joined(separator: "\n"))) + "\nreturn __scope;"
    }

    private static func nameless(_ source: String) -> String {
        return source.replacing(#/(?m)^function (__\w+)\(/#, with: { "\($0.1).displayName = \"\"; \($0.0)" })
    }

    // ECMAScript §20.2.3.5: a function of the browser does not show its source. Saka puts a mark into each
    // one, which native-source.js looks for.
    private static func marked(_ source: String) -> String {
        let mark: [UInt8] = Array("/*\u{1}*/".utf8)
        var code: [UInt8] = []
        code.reserveCapacity(source.utf8.count * 5 / 4)
        for byte: UInt8 in source.utf8 {
            code.append(byte)
            if byte == UInt8(ascii: "{"), opensFunctionOrClass(code) { code += mark }
        }
        return String(decoding: code, as: UTF8.self)
    }

    private static func opensFunctionOrClass(_ code: [UInt8]) -> Bool {
        let before: ArraySlice<UInt8> = code.dropLast()
        guard before.last == UInt8(ascii: " ") else { return false }
        if before.dropLast().last == UInt8(ascii: ")") { return true }
        let words: ArraySlice<UInt8> = before.suffix(while: { (byte: UInt8) -> Bool in
            byte == UInt8(ascii: " ") || byte == UInt8(ascii: "_") || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
                || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte | 0x20)
        })
        return words.split(separator: UInt8(ascii: " ")).contains(where: { $0.elementsEqual("class".utf8) })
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

// MARK: - Bytes before a brace

private extension ArraySlice<UInt8> {
    func suffix(while isWanted: (UInt8) -> Bool) -> ArraySlice<UInt8> {
        var start: Int = endIndex
        while start > startIndex, isWanted(self[start - 1]) { start -= 1 }
        return self[start...]
    }
}

// MARK: - RuntimeLog

enum RuntimeLog {
    case rejections
    case missingAPIs
    case calls
}
