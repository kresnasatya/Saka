import Foundation

// MARK: - LocalTabLink

@MainActor
final class LocalTabLink: TabLink {
    let content: TabContent
    private let queue: TabCommandQueue = TabCommandQueue()
    private var isRunning: Bool = false

    init(content: TabContent) {
        self.content = content
    }

    var tabID: TabID { content.laneID }
    var standIn: StandIn { content.standIn }

    func send(_ command: TabCommand) {
        queue.push(command)
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        while case let next: [TabCommand] = queue.drain(), !next.isEmpty {
            for command: TabCommand in next { content.run(command) }
        }
    }

    func readNow<Value>(_ read: (TabContent) -> Value) -> Value {
        return read(content)
    }
}
