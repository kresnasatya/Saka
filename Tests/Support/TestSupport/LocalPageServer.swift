import Foundation
import Network

final class LocalPageServer: @unchecked Sendable {
    enum Reply {
        case page(String)
        case redirect(String)
        case routes([String: String])
        case canonicalHost(String, page: String, cookies: [String] = [])
        case signIn(cookie: String, page: String)
        case answer(status: Int, headers: [String: String], body: String)
        case bytes(Data, type: String)
        case hangUp
        case silence
        case held
    }

    struct Request: Equatable {
        let method: String
        let body: String
    }

    private struct Incoming {
        let request: Request
        let head: String
        let host: String
        let cookie: String?
    }

    private struct Traffic {
        var incoming: [Incoming] = []
        var tlsAttempts: Int = 0
        var held: [(incoming: Incoming, connection: NWConnection)] = []
    }

    private let listener: NWListener
    private let lock: NSLock = NSLock()
    private var reply: Reply
    private var traffic: Traffic = Traffic()

    var requests: [Request] { lock.withLock({ traffic.incoming.map(\.request) }) }
    var heads: [String] { lock.withLock({ traffic.incoming.map(\.head) }) }
    var cookies: [String?] { lock.withLock({ traffic.incoming.map(\.cookie) }) }
    var secureAttempts: Int { lock.withLock({ traffic.tlsAttempts }) }

    init(reply: Reply) throws {
        self.listener = try NWListener(using: .tcp, on: .any)
        self.reply = reply
    }

    func setReply(_ newReply: Reply) {
        let held: [(incoming: Incoming, connection: NWConnection)] = lock.withLock({
            reply = newReply
            defer { traffic.held = [] }
            return traffic.held
        })
        for (incoming, connection) in held { answer(incoming, with: newReply, on: connection) }
    }

    func start() async throws -> String {
        let queue: DispatchQueue = DispatchQueue(label: "local-page-server")
        listener.newConnectionHandler = { [self] (connection: NWConnection) in
            connection.start(queue: queue)
            receive(connection, buffer: Data())
        }
        let port: UInt16 = try await withCheckedThrowingContinuation({ (continuation: CheckedContinuation<UInt16, any Error>) in
            listener.stateUpdateHandler = { [listener] (state: NWListener.State) in
                switch state {
                case .ready:
                    listener.stateUpdateHandler = nil
                    continuation.resume(returning: listener.port?.rawValue ?? 0)
                case .failed(let error):
                    listener.stateUpdateHandler = nil
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            listener.start(queue: queue)
        })
        return "http://127.0.0.1:\(port)/page"
    }

    func stop() {
        listener.cancel()
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) {
            [self] (data: Data?, _, isComplete: Bool, error: NWError?) in
            var received: Data = buffer
            if let data { received.append(data) }
            if received.first == Self.tlsHandshakeRecord {
                lock.withLock({ traffic.tlsAttempts += 1 })
                connection.cancel()
            } else if let incoming: Incoming = Self.parse(received) {
                respond(to: incoming, on: connection)
            } else if isComplete || error != nil {
                connection.cancel()
            } else {
                receive(connection, buffer: received)
            }
        }
    }

    private func respond(to incoming: Incoming, on connection: NWConnection) {
        let current: Reply = lock.withLock({
            traffic.incoming.append(incoming)
            if case .held = reply { traffic.held.append((incoming, connection)) }
            return reply
        })
        if incoming.head.hasPrefix("GET /hop/") { return sendRedirect(to: "/landed", cookies: [], on: connection) }
        answer(incoming, with: current, on: connection)
    }

    private func answer(_ incoming: Incoming, with reply: Reply, on connection: NWConnection) {
        switch reply {
        case .held:
            break
        case .hangUp:
            connection.cancel()
        case .silence:
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1, completion: { (_, _, _, _) in connection.cancel() })
        case .page(let html):
            sendPage(html, cookies: [], on: connection)
        case .answer(let status, let headers, let body):
            sendAnswer(status, headers: headers, body: Data(body.utf8), on: connection)
        case .bytes(let body, let type):
            sendAnswer(200, headers: ["Content-Type": type], body: body, on: connection)
        case .redirect(let location):
            sendRedirect(to: location, cookies: [], on: connection)
        case .routes(let targets):
            let path: String = incoming.head.split(separator: " ", maxSplits: 2).dropFirst().first.map({ String($0) }) ?? ""
            guard let target: String = targets[path] else { return sendPage("", cookies: [], on: connection) }
            sendRedirect(to: target, cookies: [], on: connection)
        case .canonicalHost(let canonical, let html, let cookies):
            if incoming.host == canonical {
                sendPage(html, cookies: cookies, on: connection)
            } else {
                sendRedirect(to: "http://\(canonical)/page", cookies: [], on: connection)
            }
        case .signIn(let cookie, let html):
            if incoming.cookie?.components(separatedBy: "; ").contains(cookie) == true {
                sendPage(html, cookies: [], on: connection)
            } else {
                sendRedirect(to: "http://\(incoming.host)/page", cookies: [cookie], on: connection)
            }
        }
    }

    private func sendPage(_ html: String, cookies: [String], on connection: NWConnection) {
        let body: Data = Data(html.utf8)
        let head: String =
            "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(body.count)\r\n\(Self.setCookieLines(cookies))Connection: close\r\n\r\n"
        send(Data(head.utf8) + body, on: connection)
    }

    private func sendAnswer(_ status: Int, headers: [String: String], body: Data, on connection: NWConnection) {
        let lines: String = headers.map({ (name: String, value: String) -> String in "\(name): \(value)\r\n" }).joined()
        let head: String = "HTTP/1.1 \(status) Answer\r\n\(lines)Content-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        send(Data(head.utf8) + body, on: connection)
    }

    private func sendRedirect(to location: String, cookies: [String], on connection: NWConnection) {
        let head: String =
            "HTTP/1.1 302 Found\r\nLocation: \(location)\r\n\(Self.setCookieLines(cookies))Content-Length: 0\r\nConnection: close\r\n\r\n"
        send(Data(head.utf8), on: connection)
    }

    private static func setCookieLines(_ cookies: [String]) -> String {
        cookies.map({ (value: String) -> String in "Set-Cookie: \(value)\r\n" }).joined()
    }

    private func send(_ data: Data, on connection: NWConnection) {
        connection.send(
            content: data,
            completion: .contentProcessed({ (_: NWError?) in connection.cancel() })
        )
    }

    // RFC 8446 §4.1.2 and §5.1: a client opens with a ClientHello, carried in a handshake
    // record, type 22.
    private static let tlsHandshakeRecord: UInt8 = 22

    private static func parse(_ data: Data) -> Incoming? {
        let separator: Data = Data("\r\n\r\n".utf8)
        guard let end: Range<Data.Index> = data.range(of: separator) else { return nil }
        let head: String = String(decoding: data[data.startIndex..<end.lowerBound], as: UTF8.self)
        let lines: [Substring] = head.split(separator: "\r\n")
        let method: String = lines.first.map({ String($0.prefix(while: { $0 != " " })) }) ?? ""
        let length: Int = headerValue("content-length", in: lines).flatMap({ Int($0) }) ?? 0
        let body: Data = data[end.upperBound...]
        guard body.count >= length else { return nil }
        let request: Request = Request(method: method, body: String(decoding: body.prefix(length), as: UTF8.self))
        return Incoming(request: request, head: head, host: headerValue("host", in: lines) ?? "", cookie: headerValue("cookie", in: lines))
    }

    private static func headerValue(_ name: String, in lines: [Substring]) -> String? {
        let prefix: String = name + ":"
        guard let line: Substring = lines.first(where: { $0.lowercased().hasPrefix(prefix) }) else { return nil }
        return line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
    }
}
