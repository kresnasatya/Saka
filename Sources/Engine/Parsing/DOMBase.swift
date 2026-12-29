import Foundation

// MARK: - DOMBase

struct DOMBase {
    var parent: NodeID?
    var children: [NodeID]
    var style: StyleFields
    var state: DOMState
}

extension DOMBase {
    @MainActor
    init(epoch: StyleEpoch) {
        self.parent = nil
        self.children = []
        self.style = StyleFields(epoch: epoch)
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
