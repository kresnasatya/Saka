import Foundation

// MARK: - NetworkLog

final class NetworkLog: @unchecked Sendable {
    struct Entry {
        let number: Int
        let start: Date
    }

    static let ifEnabled: NetworkLog? = {
        guard ProcessInfo.processInfo.environment["SAKA_NETWORK_LOG"] == "1" else { return nil }
        FileManager.default.createFile(atPath: "network.log", contents: nil, attributes: [.posixPermissions: 0o600])
        let file: FileHandle? = FileHandle(forWritingAtPath: "network.log")
        let startedAt: Date = Date()
        return NetworkLog(output: { (line: String) -> Void in
            let time: String = String(format: "%9.3f", Date().timeIntervalSince(startedAt))
            file?.write(Data("\(time) \(line)\n".utf8))
        })
    }()

    private static let shownFields: Set<String> = ["accept", "content-type", "origin", "sec-fetch-dest", "sec-fetch-mode", "sec-fetch-site"]

    private let output: @Sendable (String) -> Void
    private let lock: NSLock = NSLock()
    private var count: Int = 0

    init(output: @escaping @Sendable (String) -> Void) {
        self.output = output
    }

    // MARK: - Events

    func begin(_ request: HTTPRequest) -> Entry {
        let size: String = request.body.map({ " \($0.count) bytes" }) ?? ""
        let fields: [String] = request.headers.values.sorted(by: { $0.key < $1.key }).map({ (name: String, value: String) -> String in
            Self.shownFields.contains(name.lowercased()) ? "\(name): \(value)" : name
        })
        return lock.withLock({
            count += 1
            output("#\(count) \(request.method) \(Self.address(request.url))\(size) [\(fields.joined(separator: ", "))]")
            return Entry(number: count, start: Date())
        })
    }

    func redirect(_ entry: Entry, to proposed: HTTPRequest, followed next: HTTPRequest?) {
        let target: HTTPRequest = next ?? proposed
        write(entry, "redirect to \(target.method) \(Self.address(target.url))\(next == nil ? " (not followed)" : "")")
    }

    func end(_ entry: Entry, with response: HTTPResponse) {
        let details: [String?] = [String(response.status), response.timing?.protocolName, response.headers["Content-Type"], "\(response.body.count) bytes"]
        let scheme: Substring? = response.headers["WWW-Authenticate"]?.split(separator: " ").first
        let challenge: String = scheme.map({ ", asks for \($0)" }) ?? ""
        write(entry, "\(details.compactMap({ $0 }).filter({ !$0.isEmpty }).joined(separator: " "))\(challenge) \(Self.time(since: entry.start))")
    }

    func fail(_ entry: Entry, with error: any Error) {
        let details: NSError = error as NSError
        let isCancelled: Bool = error is CancellationError || (details.domain == NSURLErrorDomain && details.code == NSURLErrorCancelled)
        let reason: String = isCancelled ? "cancelled" : "failed with \(details.domain) \(details.code)"
        write(entry, "\(reason) \(Self.time(since: entry.start))")
    }

    // MARK: - Text

    private func write(_ entry: Entry, _ text: String) {
        lock.withLock({ output("#\(entry.number) \(text)") })
    }

    private static func time(since start: Date) -> String {
        return "\(Int(Date().timeIntervalSince(start) * 1000)) ms"
    }

    private static func address(_ url: URL) -> String {
        let text: String = url.absoluteString
        guard let mark: String.Index = text.firstIndex(of: "?") else { return text }
        let names: [String] = text[text.index(after: mark)...].split(separator: "&").map({ (part: Substring) -> String in
            part.firstIndex(of: "=").map({ "\(part[..<$0])=…" }) ?? "…"
        })
        return "\(text[..<mark])?\(names.joined(separator: "&"))"
    }
}
