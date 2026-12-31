import Foundation

// MARK: - DOMBase

struct DOMBase {
    var parent: NodeID?
    var children: [NodeID]
    var flags: DOMFlags
}

extension DOMBase {
    init() {
        self.parent = nil
        self.children = []
        self.flags = DOMFlags()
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
