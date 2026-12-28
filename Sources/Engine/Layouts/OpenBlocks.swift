import Foundation

// MARK: - OpenBlocks

struct OpenBlocks {
    var blocks: [OpenBlock] = []
    var containers: [OpenContainer] = []
    var lines: [OpenLines] = []
    var absolutes: [OpenAbsolutes] = []

    var isEmpty: Bool {
        return blocks.isEmpty && lines.isEmpty && absolutes.isEmpty
    }

    var depth: OpenDepth {
        return OpenDepth(blocks: blocks.count, lines: lines.count)
    }

    var lastIsPlacingAbsolutes: Bool {
        return !absolutes.isEmpty && absolutes[absolutes.count - 1].depth == depth
    }

    var lastIsPlacingLines: Bool {
        return !lines.isEmpty && lines[lines.count - 1].depth == blocks.count
    }

    var lastIsContainer: Bool {
        return !containers.isEmpty && containers[containers.count - 1].id == blocks[blocks.count - 1].id
    }
}

// MARK: - OpenDepth

struct OpenDepth: Equatable {
    let blocks: Int
    let lines: Int
}
