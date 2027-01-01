// MARK: - MessagePortBridge

final class MessagePortBridge {
    private let owner: @MainActor () -> JSRuntime?

    init(owner: @escaping @MainActor () -> JSRuntime?) {
        self.owner = owner
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("_makeChannel", {
            [owner] () -> [Int] in
            MainActor.assumeIsolated({ owner().map({ $0.messagePorts.makeChannel(for: $0) }) ?? [0, 0] })
        })

        functions.define("_portPost", {
            [owner] (id: Int, data: String, ports: [Int]) -> Void in
            MainActor.assumeIsolated({
                guard let owner: JSRuntime = owner() else { return }
                owner.messagePorts.post(PortMessage(data: data, ports: ports), from: id, by: owner)
            })
        })

        functions.define("_portStart", {
            [owner] (id: Int) -> Void in
            MainActor.assumeIsolated({
                guard let owner: JSRuntime = owner() else { return }
                owner.messagePorts.start(id, by: owner)
            })
        })

        functions.define("_closePorts", {
            [owner] (ids: [Int]) -> Void in
            MainActor.assumeIsolated({
                guard let owner: JSRuntime = owner() else { return }
                owner.messagePorts.close(ids, by: owner)
            })
        })

        functions.define("_movePorts", {
            [owner] (ids: [Int]) -> Void in
            MainActor.assumeIsolated({
                guard let owner: JSRuntime = owner(), owner.messagePorts.send(ids, from: owner) else { return }
                owner.messagePorts.receive(ids, by: owner)
            })
        })
    }
}
