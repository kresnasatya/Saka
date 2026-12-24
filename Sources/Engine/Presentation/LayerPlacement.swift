import Foundation

public struct LayerPlacement: Sendable {
    public let key: LayerPlacementKey
    public let image: any BrowserImage
    public let frame: Rect
    public let effect: LayerEffect?

    public init(key: LayerPlacementKey, image: any BrowserImage, frame: Rect, effect: LayerEffect? = nil) {
        self.key = key
        self.image = image
        self.frame = frame
        self.effect = effect
    }

    public var zIndex: Int {
        switch key {
            case .tile(let zIndex, _, _): return zIndex
            case .composited(let zIndex): return zIndex
        }
    }
}
