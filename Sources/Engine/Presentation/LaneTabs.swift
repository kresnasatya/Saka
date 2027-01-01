// MARK: - LaneTabs

struct LaneTabs {
    private var presentations: [TabID: TabPresentation] = [:]
    var active: TabID?

    var current: TabPresentation {
        get { active.flatMap({ presentations[$0] }) ?? .empty }
        set {
            guard let active: TabID else { return }
            presentations[active] = newValue
        }
    }

    subscript(id: TabID) -> TabPresentation? { presentations[id] }

    mutating func open(_ id: TabID, _ presentation: TabPresentation) {
        presentations[id] = presentation
    }

    mutating func update(_ id: TabID, _ change: (inout TabPresentation) -> Void) {
        guard var presentation: TabPresentation = presentations.removeValue(forKey: id) else { return }
        change(&presentation)
        presentations[id] = presentation
    }

    mutating func close(_ id: TabID) {
        presentations[id] = nil
        if active == id { active = nil }
    }
}
