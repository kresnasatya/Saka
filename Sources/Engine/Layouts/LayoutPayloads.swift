import Foundation

// MARK: - LayoutPayloads

struct LayoutPayloads {
    var blocks: PayloadColumn<BlockData> = PayloadColumn(empty: BlockData())
    var lines: PayloadColumn<LineData> = PayloadColumn(empty: LineData())
    var texts: PayloadColumn<TextData> = PayloadColumn(empty: .empty)

    mutating func add(_ payload: LayoutPayload) -> LayoutKind {
        switch payload {
        case .document: return .document
        case .block(let data): return .block(blocks.add(data))
        case .line(let data): return .line(lines.add(data))
        case .text(let data): return .text(texts.add(data))
        case .embed(let data): return .embed(data)
        }
    }

    mutating func remove(_ kind: LayoutKind) {
        switch kind {
        case .block(let slot): blocks.remove(slot)
        case .line(let slot): lines.remove(slot)
        case .text(let slot): texts.remove(slot)
        case .document, .embed: break
        }
    }
}
