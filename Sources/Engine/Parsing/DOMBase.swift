import Foundation

// MARK: - DOMBase

struct DOMBase {
    var parent: NodeID?
    var children: [NodeID]
    var state: DOMState
}

extension DOMBase {
    init() {
        self.parent = nil
        self.children = []
        self.state = DOMState()
    }
}

// MARK: - DOMState

struct DOMState {
    var flags: DOMFlags
    var animations: [AnimationKey: Animation]
}

extension DOMState {
    init() {
        self.flags = DOMFlags()
        self.animations = [:]
    }
}

// MARK: - DOMFlags

struct DOMFlags {
    var interaction: InteractionFlags
    var satisfiedHas: Set<Int>
    var isValid: Bool?
}

extension DOMFlags {
    init() {
        self.interaction = InteractionFlags()
        self.satisfiedHas = []
        self.isValid = nil
    }
}
