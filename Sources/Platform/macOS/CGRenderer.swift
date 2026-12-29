import Engine
import CoreGraphics
import CoreText
import CoreImage
import Foundation

public final class CGRenderer: Renderer {
    private let cg: CGContext
    private let canvasSize: Size
    private let target: RasterTarget
    private static let ciContext: CIContext = CIContext(options: nil)

    init(cg: CGContext, canvasSize: Size, target: RasterTarget) {
        self.cg = cg
        self.canvasSize = canvasSize
        self.target = target
    }

    public func saveState() { cg.saveGState() }
    public func restoreState() { cg.restoreGState() }
    public func translateBy(x: CGFloat, y: CGFloat) { cg.translateBy(x: x, y: y) }
    public func scaleBy(x: CGFloat, y: CGFloat) { cg.scaleBy(x: x, y: y) }
    public func clip(to rect: Rect) { cg.clip(to: rect.cgRect) }

    public func clip(to path: BrowserPath) {
        cg.addPath(path)
        cg.clip(using: path.fillRule.cgFillRule)
    }

    public func clipRRect(_ rect: Rect, radii: CornerRadii) {
        cg.addPath(roundedRectPath(rect: rect, radii: radii))
        cg.clip()
    }

    public func fillRect(_ rect: Rect, color: BrowserColor) {
        cg.setFillColor(color.cgColor)
        cg.fill(rect.cgRect)
    }

    public func fillRRect(_ rect: Rect, radii: CornerRadii, color: BrowserColor) {
        let path: BrowserPath = roundedRectPath(rect: rect, radii: radii)
        cg.setFillColor(color.cgColor)
        cg.addPath(path)
        cg.fillPath()
    }

    public func fillRing(outer: ClipShape, inner: ClipShape, color: BrowserColor) {
        cg.setFillColor(color.cgColor)
        cg.addPath(roundedRectPath(rect: outer.rect, radii: outer.radii))
        cg.addPath(roundedRectPath(rect: inner.rect, radii: inner.radii))
        cg.fillPath(using: .evenOdd)
    }

    public func fillBorderSide(_ side: BorderSidePaint) {
        cg.saveGState()
        cg.setShouldAntialias(false)
        cg.addPath(side.region.path)
        cg.clip()
        cg.setShouldAntialias(true)
        cg.addPath(roundedRectPath(rect: side.band.outer.rect, radii: side.band.outer.radii))
        cg.addPath(roundedRectPath(rect: side.band.inner.rect, radii: side.band.inner.radii))
        cg.clip(using: .evenOdd)
        if let dash: BorderDash = side.dash {
            cg.setStrokeColor(side.color.cgColor)
            cg.setLineWidth(dash.lineWidth)
            cg.setLineCap(dash.on == 0 ? .round : .butt)
            cg.setLineDash(phase: 0, lengths: [dash.on, dash.off])
            cg.addPath(dash.line.path)
            cg.strokePath()
        } else {
            cg.setFillColor(side.color.cgColor)
            cg.fill(side.band.outer.rect.cgRect)
        }
        cg.restoreGState()
    }

    public func strokeSegment(from: Point, to: Point, color: BrowserColor, lineWidth: CGFloat) {
        cg.setStrokeColor(color.cgColor)
        cg.setLineWidth(lineWidth)
        cg.move(to: from.cgPoint)
        cg.addLine(to: to.cgPoint)
        cg.strokePath()
    }

    public func strokeRect(_ rect: Rect, color: BrowserColor, lineWidth: CGFloat) {
        cg.setStrokeColor(color.cgColor)
        cg.setLineWidth(lineWidth)
        cg.stroke(rect.cgRect)
    }

    public func clearRect(_ rect: Rect) { cg.clear(rect.cgRect) }
    public func concatenate(_ transform: AffineTransform) { cg.concatenate(transform.cgAffineTransform) }

    public func fillPath(_ path: BrowserPath, paint: RenderPaint) {
        cg.saveGState()
        cg.addPath(path)
        switch paint {
        case .color(let color):
            cg.setFillColor(color.cgColor)
            cg.fillPath(using: path.fillRule.cgFillRule)
        case .gradient(let gradient):
            cg.clip(using: path.fillRule.cgFillRule)
            cg.drawGradient(gradient)
        }
        cg.restoreGState()
    }

    public func strokePath(_ path: BrowserPath, paint: RenderPaint, lineWidth: CGFloat) {
        cg.saveGState()
        cg.setLineWidth(lineWidth)
        cg.addPath(path)
        switch paint {
        case .color(let color):
            cg.setStrokeColor(color.cgColor)
            cg.strokePath()
        case .gradient(let gradient):
            cg.replacePathWithStrokedPath()
            cg.clip()
            cg.drawGradient(gradient)
        }
        cg.restoreGState()
    }

    public func drawText(_ text: String, font: BrowserFont, color: BrowserColor, at point: Point) {
        guard font.size > 0 else { return }
        let attrs: NSAttributedString = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font.ctFont,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
        ])
        let line: CTLine = CTLineCreateWithAttributedString(attrs)
        cg.saveGState()
        cg.translateBy(x: point.x, y: point.y + font.ascent)
        cg.scaleBy(x: 1, y: -1)
        cg.textMatrix = .identity
        cg.textPosition = .zero
        cg.setFillColor(color.cgColor)
        CTLineDraw(line, cg)
        cg.restoreGState()
    }

    public func drawImage(_ image: any BrowserImage, in rect: Rect) {
        cg.saveGState()
        cg.translateBy(x: rect.left, y: rect.bottom)
        cg.scaleBy(x: 1, y: -1)
        cg.draw(image.cgImage, in: CGRect(x: 0, y:0, width: rect.right - rect.left, height: rect.bottom - rect.top))
        cg.restoreGState()
    }

    public func drawImage(_ image: any BrowserImage, in rect: Rect, rendering: ImageRendering) {
        cg.saveGState()
        switch rendering {
            case .crispEdges: cg.interpolationQuality = .none
            case .highQuality: cg.interpolationQuality = .high
            case .auto: break
        }
        drawImage(image, in: rect)
        cg.restoreGState()
    }

    public func drawLayer(_ options: LayerOptions, content: (any Renderer) -> Void) {
        if let blur = options.blur, blur > 0 {
            guard let surface: CGBitmapSurface = CGBitmapSurface(size: canvasSize, target: target) else { return }
            content(surface.renderer)
            guard let layerImage: any BrowserImage = surface.makeImage() else { return }
            var ci: CIImage = CIImage(cgImage: layerImage.cgImage)
            let extent: CGRect = ci.extent
            ci = ci.clampedToExtent()
            ci = ci.applyingGaussianBlur(sigma: blur / 2)
            ci = ci.cropped(to: extent)
            guard let blurred = Self.ciContext.createCGImage(ci, from: extent) else { return }
            drawImage(CGBrowserImage(blurred), in: Rect(left: 0, top: 0, right: canvasSize.width, bottom: canvasSize.height))
        } else {
            cg.saveGState()
            if let o = options.opacity { cg.setAlpha(CGFloat(o)) }
            if let m = options.blendMode { cg.setBlendMode(m.cgBlendMode) }
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
            content(self)
            cg.endTransparencyLayer()
            cg.restoreGState()
        }
    }
}
