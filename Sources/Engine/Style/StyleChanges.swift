import Foundation

// MARK: - StyleChanges

struct StyleChanges {
    var kinds: StyleChangeKinds = []
    var fontSizes: [FontSizeChange] = []
    var contentVisibility: [NodeID] = []
    var transforms: [TransformNote] = []

    static func paintStyleChanged(old: ComputedStyle, new: ComputedStyle) -> Bool {
        return StyleProperty.paintStyle.contains {
            !old.matches(new, for: $0)
        }
    }
}

// MARK: - StyleChangeKinds

struct StyleChangeKinds: OptionSet {
    let rawValue: Int

    static let paint: StyleChangeKinds = StyleChangeKinds(rawValue: 1)
    static let layout: StyleChangeKinds = StyleChangeKinds(rawValue: 2)
    static let structure: StyleChangeKinds = StyleChangeKinds(rawValue: 4)
}

// MARK: - FontSizeChange

struct FontSizeChange {
    let node: NodeID
    let tag: String
    let from: CGFloat
    let to: CGFloat
}

// MARK: - TransformNote

struct TransformNote {
    let node: NodeID
    let hasTransform: Bool
}
