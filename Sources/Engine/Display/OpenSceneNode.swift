import Foundation

// MARK: - OpenSceneNode

struct OpenSceneNode {
    let slot: SceneSlot
    let boxes: [InlineBox]?
    let outerWindow: PaintWindow
    var contents: OpenSceneContents
}

// MARK: - Helpers

struct SceneSlot {
    let id: LayoutID
    let index: Int
    let parent: Int?
}

struct OpenSceneContents {
    let scrollport: PaintWindow?
    let ids: [LayoutID]
    var built: [Int] = []
    private var next: Int = 0

    init(scrollport: PaintWindow?, ids: [LayoutID]) {
        self.scrollport = scrollport
        self.ids = ids
        built.reserveCapacity(ids.count)
    }

    mutating func popNext() -> LayoutID? {
        guard next < ids.count else { return nil }
        defer { next += 1 }
        return ids[next]
    }
}
