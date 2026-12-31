import Foundation

public struct LayerEffect: Sendable {
    public let key: NodeKey?
    public let opacity: Double
    public let translation: Point
    public let blendMode: BrowserBlendMode?
    public let clipRect: Rect?

    init(key: NodeKey? = nil, opacity: Double = 1, translation: Point = .zero, blendMode: BrowserBlendMode? = nil, clipRect: Rect? = nil) {
        self.key = key
        self.opacity = opacity
        self.translation = translation
        self.blendMode = blendMode
        self.clipRect = clipRect
    }
}
