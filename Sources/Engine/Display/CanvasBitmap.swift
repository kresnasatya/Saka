import Foundation

// MARK: - CanvasBitmap

final class CanvasBitmap {
    private(set) var size: Size
    private var shown: CanvasLayer
    // HTML §4.12.5.5: a canvas has one pixel for each unit. The shown layer is as fine as the screen, so a script reads another one.
    private var readable: CanvasLayer?
    private var commands: [CanvasCommand] = []

    init?(size: Size, scale: CGFloat) {
        guard let shown: CanvasLayer = CanvasLayer(size: size, scale: scale) else { return nil }
        self.size = size
        self.shown = shown
    }

    var scale: CGFloat { shown.scale }
    var image: (any BrowserImage)? { shown.surface.makeImage() }
    var readableImage: (any BrowserImage)? { readableSurface()?.makeImage() }

    func setScale(_ scale: CGFloat) -> Bool {
        guard abs(scale - shown.scale) > 0.001, var next: CanvasLayer = CanvasLayer(size: size, scale: scale) else { return false }
        next.draw(commands)
        shown = next
        return true
    }

    func reset(to size: Size) -> Bool {
        guard let next: CanvasLayer = CanvasLayer(size: size, scale: shown.scale) else { return false }
        self.size = size
        shown = next
        readable = nil
        commands.removeAll()
        return true
    }

    func draw(_ command: CanvasCommand, hidesOthers: Bool = false) {
        if hidesOthers {
            commands.removeAll()
            shown.startOver()
            readable?.startOver()
        }
        commands.append(command)
        shown.draw(commands)
    }

    func pixels(_ area: PixelArea) -> [UInt32] {
        return readableSurface()?.readPixels(area).map(PremultipliedPixel.straight) ?? Array(repeating: 0, count: area.count)
    }

    private func readableSurface() -> (any BitmapSurface)? {
        if shown.scale == 1 { return shown.surface }
        if readable == nil { readable = CanvasLayer(size: size, scale: 1) }
        readable?.draw(commands)
        return readable?.surface
    }
}
