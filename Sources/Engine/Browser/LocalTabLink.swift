import Foundation

// MARK: - LocalTabLink

@MainActor
final class LocalTabLink: TabLink {
    let content: TabContent

    init(content: TabContent) {
        self.content = content
    }

    var tabID: TabID { content.laneID }
    var standIn: StandIn { content.standIn }

    func send(_ command: TabCommand) {
        content.run(command)
    }

    func readNow<Value>(_ read: (TabContent) -> Value) -> Value {
        return read(content)
    }
}
