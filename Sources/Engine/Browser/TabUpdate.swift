// MARK: - TabUpdate

enum TabUpdate: Sendable {
    case facts(TabFacts)
    case cursor(CursorKind)
    case answer(token: Int, TabAnswer)
    case needsAnimationFrame
    case willPaint(isNew: Bool)
    case scrolled
    case accessibility(AccessibilityTree)
    case forgotten([NodeID], document: DocumentID)
}

// MARK: - TabUpdateEnvelope

struct TabUpdateEnvelope: Sendable {
    let tab: TabID
    let sequence: UInt64
    let update: TabUpdate
}
