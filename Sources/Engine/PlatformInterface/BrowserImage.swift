// MARK: - BrowserImage

public protocol BrowserImage: AnyObject, Sendable {
    var width: Int { get }
    var height: Int { get }
    var nativeImage: AnyObject { get }

    func cropped(to rect: Rect) -> (any BrowserImage)?
    func draw(on renderer: any Renderer, in rect: Rect, rendering: ImageRendering)
}

extension BrowserImage {
    public func draw(on renderer: any Renderer, in rect: Rect, rendering: ImageRendering) {
        renderer.drawImage(self, in: rect, rendering: rendering)
    }
}
