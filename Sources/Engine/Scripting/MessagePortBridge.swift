// MARK: - MessagePortBridge

final class MessagePortBridge {
    private let owner: @MainActor () -> JSRuntime?

    init(owner: @escaping @MainActor () -> JSRuntime?) {
        self.owner = owner
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("_makeChannel", {
            [owner] () -> [Int] in
            MainActor.assumeIsolated({ owner().map({ MessagePortStore.shared.makeChannel(for: $0) }) ?? [0, 0] })
        })

        functions.define("_portPost", {
            [owner] (id: Int, data: String, ports: [Int]) -> Void in
            MainActor.assumeIsolated({
                guard let owner: JSRuntime = owner() else { return }
                MessagePortStore.shared.post(PortMessage(data: data, ports: ports), from: id, by: owner)
            })
        })

        functions.define("_portStart", {
            [owner] (id: Int) -> Void in
            MainActor.assumeIsolated({
                guard let owner: JSRuntime = owner() else { return }
                MessagePortStore.shared.start(id, by: owner)
            })
        })

        functions.define("_closePorts", {
            [owner] (ids: [Int]) -> Void in
            MainActor.assumeIsolated({
                guard let owner: JSRuntime = owner() else { return }
                MessagePortStore.shared.close(ids, by: owner)
            })
        })

        functions.define("_movePorts", {
            [owner] (ids: [Int]) -> Void in
            MainActor.assumeIsolated({
                guard let owner: JSRuntime = owner(), MessagePortStore.shared.send(ids, from: owner) else { return }
                MessagePortStore.shared.receive(ids, by: owner)
            })
        })
    }
}
