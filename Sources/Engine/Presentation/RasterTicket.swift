import Foundation

// MARK: - RasterTicket

struct RasterTicket: Sendable {
    let tab: TabID
    let rasterizer: FrameRasterizer
    let signature: FrameSignature
    let frameStart: Date?
}
