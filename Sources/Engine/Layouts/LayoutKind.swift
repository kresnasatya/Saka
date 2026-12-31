import Foundation

// MARK: - LayoutKind

enum LayoutKind {
    case document
    case block(PayloadSlot)
    case line(PayloadSlot)
    case text(PayloadSlot)
    case embed(EmbedData)
}

// MARK: - LayoutPayload

enum LayoutPayload {
    case document
    case block(BlockData)
    case line(LineData)
    case text(TextData)
    case embed(EmbedData)
}
