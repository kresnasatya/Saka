import Foundation

// MARK: - CascadeLayer

struct CascadeLayer: Hashable, Sendable {
    let path: [String]

    // CSS Cascade 5 §6.4.2.1: every unnamed layer is a layer of its own. A name cannot hold
    // a space, so this one never meets a name from a stylesheet.
    static func unnamed() -> CascadeLayer {
        return CascadeLayer(path: ["unnamed \(UUID().uuidString)"])
    }

    func nested(in parent: CascadeLayer?) -> CascadeLayer {
        return CascadeLayer(path: (parent?.path ?? []) + path)
    }
}
