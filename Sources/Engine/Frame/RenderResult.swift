// MARK: - RenderResult

struct RenderResult {
    var style: StyleOutcome
    var layout: LayoutOutcome
}

// MARK: - StyleOutcome

struct StyleOutcome {
    var result: StyleResult
    let effects: StyleEffects
}

// MARK: - LayoutOutcome

struct LayoutOutcome {
    var tree: LayoutTree?
    let effects: [LayoutEffect]
    let removed: Set<LayoutID>
    let progress: Progress

    enum Progress: Sendable {
        case idle
        case clean
        case laidOut
        case built
    }
}
