import Foundation

// MARK: - SVGImage

final class SVGImage: BrowserImage {
    private static let largestSide: CGFloat = 1_000_000

    private let drawing: SVGDrawing
    private let area: Rect

    var width: Int { Self.pixels(area.width) }
    var height: Int { Self.pixels(area.height) }
    var nativeImage: AnyObject { self }

    convenience init?(data: Data) {
        guard let drawing: SVGDrawing = SVGDrawingParser.parse(data) else { return nil }
        self.init(drawing: drawing, area: Rect(origin: .zero, size: drawing.size))
    }

    private init(drawing: SVGDrawing, area: Rect) {
        self.drawing = drawing
        self.area = area
    }

    func cropped(to rect: Rect) -> (any BrowserImage)? {
        let part: Rect = rect.translated(dx: area.left, dy: area.top).intersect(area)
        guard part.width > 0, part.height > 0 else { return nil }
        return SVGImage(drawing: drawing, area: part)
    }

    func draw(on renderer: any Renderer, in rect: Rect, rendering: ImageRendering) {
        let whole: Rect = Rect(origin: .zero, size: drawing.size)
        guard area != whole else {
            drawing.draw(on: renderer, in: rect)
            return
        }
        renderer.saveState()
        renderer.clip(to: rect)
        renderer.translateBy(x: rect.left, y: rect.top)
        renderer.scaleBy(x: rect.width / area.width, y: rect.height / area.height)
        renderer.translateBy(x: -area.left, y: -area.top)
        drawing.draw(on: renderer, in: whole)
        renderer.restoreState()
    }

    private static func pixels(_ length: CGFloat) -> Int {
        Int(min(max(length.rounded(), 1), largestSide))
    }
}
