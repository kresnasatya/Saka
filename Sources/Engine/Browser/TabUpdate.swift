// MARK: - TabUpdate

enum TabUpdate: Sendable {
    case facts(TabFacts)
    case cursor(CursorKind)
    case keyAnswer(token: Int, used: Bool)
}

// MARK: - TabUpdateEnvelope

struct TabUpdateEnvelope: Sendable {
    let tab: TabID
    let sequence: UInt64
    let update: TabUpdate
}
