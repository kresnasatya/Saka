// MARK: - MessagePortStore

// HTML §9.4.4: the two ports of a channel can be in different pages, also of different origins, so
// Saka keeps them outside the pages. A page uses only the ports it owns.
@MainActor
final class MessagePortStore {
    static let shared: MessagePortStore = MessagePortStore()

    private var ports: [Int: Port] = [:]
    private var lastID: Int = 0

    func ports(of owner: JSRuntime) -> [Int] {
        return ports.filter({ $0.value.owner === owner }).map(\.key)
    }

    func makeChannel(for owner: JSRuntime) -> [Int] {
        close(ports.filter({ $0.value.owner == nil && $0.value.state != .moving }).map(\.key))
        let ids: [Int] = [lastID + 1, lastID + 2]
        lastID += 2
        ports[ids[0]] = Port(peer: ids[1], owner: owner)
        ports[ids[1]] = Port(peer: ids[0], owner: owner)
        return ids
    }

    // MARK: - Messages

    func start(_ id: Int, by owner: JSRuntime) {
        guard owns(owner, id), ports[id]?.state == .stopped else { return }
        ports[id]?.state = .started
        for _ in ports[id]?.waiting ?? [] { scheduleDelivery(to: id) }
    }

    // HTML §9.4.4 "message port post message steps": a port sent to itself through its own channel
    // is lost with the message.
    func post(_ message: PortMessage, from id: Int, by owner: JSRuntime) {
        guard send(message.ports, from: owner) else { return }
        guard owns(owner, id), let peer: Int = ports[id]?.peer, !message.ports.contains(peer) else {
            close(message.ports)
            return
        }
        ports[peer]?.waiting.append(message)
        if ports[peer]?.state == .started { scheduleDelivery(to: peer) }
    }

    private func scheduleDelivery(to id: Int) {
        guard let owner: JSRuntime = ports[id]?.owner else { return }
        owner.schedule("portMessage", { [weak self, weak owner] in
            guard let self, let owner, owns(owner, id), ports[id]?.state == .started, ports[id]?.waiting.isEmpty == false,
                let message: PortMessage = ports[id]?.waiting.removeFirst()
            else { return }
            receive(message.ports, by: owner)
            owner.dispatchPortMessage(message, to: id)
        })
    }

    // MARK: - Owners

    // HTML §9.4.4 "transfer steps": what is waiting moves along, and the port is stopped again.
    func send(_ ids: [Int], from owner: JSRuntime) -> Bool {
        guard ids.allSatisfy({ owns(owner, $0) }), Set(ids).count == ids.count else { return false }
        for id in ids {
            ports[id]?.owner = nil
            ports[id]?.state = .moving
        }
        return true
    }

    func receive(_ ids: [Int], by owner: JSRuntime) {
        for id in ids {
            ports[id]?.owner = owner
            ports[id]?.state = .stopped
        }
    }

    func close(_ ids: [Int], by owner: JSRuntime) {
        close(ids.filter({ owns(owner, $0) }))
    }

    func closeAll(of owner: JSRuntime) {
        close(ports(of: owner))
    }

    func close(_ ids: [Int]) {
        for id in ids {
            guard let port: Port = ports.removeValue(forKey: id) else { continue }
            if let peer: Int = port.peer { ports[peer]?.peer = nil }
            close(port.waiting.flatMap(\.ports))
        }
    }

    private func owns(_ owner: JSRuntime, _ id: Int) -> Bool {
        return ports[id]?.owner === owner
    }
}

// MARK: - PortMessage

struct PortMessage {
    let data: String
    let ports: [Int]
}

// MARK: - Port

private struct Port {
    enum State {
        case stopped
        case started
        case moving
    }

    var peer: Int?
    weak var owner: JSRuntime?
    var state: State = .stopped
    var waiting: [PortMessage] = []
}
