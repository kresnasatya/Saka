import Foundation

// MARK: - OpenBlocks

struct OpenBlocks {
    var blocks: [OpenBlock] = []
    var grids: [OpenGrid] = []
    var lines: [OpenLines] = []

    var isEmpty: Bool {
        return blocks.isEmpty && lines.isEmpty
    }

    var lastIsPlacingLines: Bool {
        return !lines.isEmpty && lines[lines.count - 1].depth == blocks.count
    }

    var lastIsGrid: Bool {
        return !grids.isEmpty && grids[grids.count - 1].id == blocks[blocks.count - 1].id
    }
}
