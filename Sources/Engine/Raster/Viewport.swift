import Foundation

struct Viewport: Sendable {
    let windowSize: CGSize
    let scale: ContentScale
    let colorSpace: BrowserColorSpace

    func target(scale: CGFloat) -> RasterTarget {
        return RasterTarget(scale: scale, colorSpace: colorSpace)
    }
}
