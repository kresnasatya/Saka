import Foundation

// MARK: - CanvasLayer

struct CanvasLayer {
    let scale: CGFloat
    let surface: any BitmapSurface
    private var drawnCount: Int = 0

    init?(size: Size, scale: CGFloat) {
        guard let surface: any BitmapSurface = PlatformServices.backend.makeBitmapSurface(size: size, target: RasterTarget(scale: scale)) else { return nil }
        self.scale = scale
        self.surface = surface
    }

    mutating func draw(_ commands: [CanvasCommand]) {
        for command: CanvasCommand in commands[drawnCount...] { command.draw(on: surface.renderer) }
        drawnCount = commands.count
    }

    mutating func startOver() {
        drawnCount = 0
    }
}
