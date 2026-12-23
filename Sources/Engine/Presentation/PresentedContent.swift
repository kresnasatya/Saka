import Foundation

public struct RenderedContent: Sendable {
    public var placements: [LayerPlacement] = []
    public var image: (any BrowserImage)?
    public var usesSublayers: Bool = false
    public var source: RenderedSource = RenderedSource()
}
