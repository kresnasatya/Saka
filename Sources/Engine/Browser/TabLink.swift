// MARK: - TabLink

@MainActor
protocol TabLink: AnyObject {
    var tabID: TabID { get }
    var standIn: StandIn { get }
    func send(_ command: TabCommand)
    func readNow<Value>(_ read: (TabContent) -> Value) -> Value
}
