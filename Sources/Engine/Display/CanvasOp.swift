import Foundation

// MARK: - CanvasOp
enum CanvasOp {
    case fillRect(Rect, CanvasPaint)
    case clearRect(Rect)
    case strokeRect(Rect, CanvasPaint, CGFloat)
    case fillPath(BrowserPath, CanvasPaint)
    case strokePath(BrowserPath, CanvasPaint, CGFloat)
    case fillText(String, Point, CanvasPaint, BrowserFont)
    case drawImage(any BrowserImage, Rect)
    case putImage(any BrowserImage, Rect)

    func draw(on renderer: any Renderer) {
        switch self {
            case .fillRect(let rect, let paint):
                Self.fill(BrowserPath(rect: rect), paint, on: renderer)
            case .clearRect(let rect):
                renderer.clearRect(rect)
            case .strokeRect(let rect, let paint, let width):
                Self.stroke(BrowserPath(rect: rect), paint, width: width, on: renderer)
            case .fillPath(let path, let paint):
                Self.fill(path, paint, on: renderer)
            case .strokePath(let path, let paint, let width):
                Self.stroke(path, paint, width: width, on: renderer)
            case .fillText(let text, let point, let paint, let font):
                renderer.drawText(text, font: font, color: BrowserColor(cssName: paint.solidColor), at: Point(x: point.x, y: point.y - font.ascent))
            case .drawImage(let image, let rect):
                image.draw(on: renderer, in: rect, rendering: .auto)
            case .putImage(let image, let rect):
                renderer.clearRect(rect)
                image.draw(on: renderer, in: rect, rendering: .crispEdges)
        }
    }

    private static func fill(_ path: BrowserPath, _ paint: CanvasPaint, on renderer: any Renderer) {
        guard let resolved: RenderPaint = paint.resolved() else { return }
        renderer.fillPath(path, paint: resolved)
    }

    private static func stroke(_ path: BrowserPath, _ paint: CanvasPaint, width: CGFloat, on renderer: any Renderer) {
        guard let resolved: RenderPaint = paint.resolved() else { return }
        renderer.strokePath(path, paint: resolved, lineWidth: width)
    }
}
