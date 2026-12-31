import Foundation

// MARK: - CanvasRenderingContext2D
final class CanvasRenderingContext2D {
    private let bitmap: CanvasBitmap
    private var drawing: CanvasDrawing = CanvasDrawing()
    private var gradients: CanvasGradients = CanvasGradients()
    private(set) var status: CanvasStatus = CanvasStatus()

    init?(width: CGFloat, height: CGFloat, scale: CGFloat) {
        guard let bitmap: CanvasBitmap = CanvasBitmap(size: Size(width: width, height: height), scale: scale) else { return nil }
        self.bitmap = bitmap
    }

    var width: CGFloat { bitmap.size.width }
    var height: CGFloat { bitmap.size.height }
    var revision: UInt64 { status.revision }
    var transform: CanvasTransform { drawing.state.transform }

    private var state: CanvasState { drawing.state }
    private var fillPaint: CanvasPaint { gradients.current(state.style.fillStyle) }
    private var strokePaint: CanvasPaint { gradients.current(state.style.strokeStyle) }

    // MARK: - Bitmap

    func setScale(_ scale: CGFloat) {
        if bitmap.setScale(scale) { status.revision += 1 }
    }

    func resize(width: CGFloat, height: CGFloat) {
        guard width != self.width || height != self.height else { return }
        reset(width: width, height: height)
    }

    // HTML §4.12.5.6: the canvas is empty again, so it can be read again.
    func reset(width: CGFloat, height: CGFloat) {
        let size: Size = Size(width: width, height: height)
        guard bitmap.reset(to: size) else { return }
        drawing = CanvasDrawing()
        status = CanvasStatus(revision: status.revision + 1)
    }

    func image() -> (any BrowserImage)? {
        return bitmap.image
    }

    // HTML §4.12.5.5
    func encoded(as encoding: ImageEncoding) -> Data? {
        guard let image: any BrowserImage = bitmap.readableImage else { return nil }
        return ImageFile.encode(image, as: encoding)
    }

    func pixels(_ area: PixelArea) -> [UInt32] {
        return bitmap.pixels(area)
    }

    // HTML §4.12.5.1.16: the transform has no say here.
    func putPixels(_ pixels: [UInt32], in area: PixelArea) {
        guard let image: any BrowserImage = PlatformServices.backend.makeImage(pixels: pixels.map(PremultipliedPixel.premultiplied), width: area.width, height: area.height) else { return }
        let rect: Rect = Rect(left: CGFloat(area.left), top: CGFloat(area.top), right: CGFloat(area.left + area.width), bottom: CGFloat(area.top + area.height))
        status.revision += 1
        bitmap.draw(CanvasCommand(transform: .identity, op: .putImage(image, rect)), hidesOthers: coversWholeCanvas(rect))
    }

    private func draw(_ op: CanvasOp, hidesOthers: Bool = false) {
        status.revision += 1
        bitmap.draw(CanvasCommand(transform: state.transform, op: op), hidesOthers: hidesOthers)
    }

    private func coversWholeCanvas(_ rect: Rect) -> Bool {
        let epsilon: CGFloat = 0.001
        return rect.left <= epsilon && rect.top <= epsilon && rect.right >= width - epsilon && rect.bottom >= height - epsilon
    }

    // MARK: - Rectangles, text and images

    func fillRect(_ rect: Rect) {
        let paint: CanvasPaint = fillPaint
        draw(.fillRect(rect, paint), hidesOthers: state.transform.isIdentity && paint.isOpaque && coversWholeCanvas(rect))
    }

    func clearRect(_ rect: Rect) {
        draw(.clearRect(rect), hidesOthers: state.transform.isIdentity && coversWholeCanvas(rect))
    }

    func strokeRect(_ rect: Rect) {
        draw(.strokeRect(rect, strokePaint, state.style.lineWidth))
    }

    func fillText(_ text: String, at point: Point) {
        draw(.fillText(text, point, fillPaint, state.style.font.font))
    }

    func strokeText(_ text: String, at point: Point) {
        guard !text.isEmpty else { return }
        let outline: BrowserPath = state.style.font.font.face.outline(of: text).transformed(by: AffineTransform(translationByX: point.x, byY: point.y))
        draw(.strokePath(outline, strokePaint, state.style.lineWidth))
    }

    func measureText(_ text: String) -> CanvasTextMetrics {
        return CanvasTextMetrics(text, font: state.style.font.font)
    }

    func drawImage(_ page: PageImage, source: Rect?, dest: Rect) {
        let part: (any BrowserImage)? = source.map({ page.image.cropped(to: $0) }) ?? page.image
        if !page.isReadable { status.isOriginClean = false }
        if let part: any BrowserImage { draw(.drawImage(part, dest)) }
    }

    // MARK: - Paths

    func beginPath() { drawing.path = CanvasPath() }
    func closePath() { drawing.path.close() }
    func moveTo(_ point: Point) { drawing.path.move(to: placed(point)) }
    func lineTo(_ point: Point) { drawing.path.addLine(to: placed(point)) }
    func quadraticCurveTo(_ point: Point, control: Point) { drawing.path.addQuadratic(to: placed(point), control: placed(control)) }
    func bezierCurveTo(_ point: Point, control1: Point, control2: Point) { drawing.path.addCurve(to: placed(point), control1: placed(control1), control2: placed(control2)) }
    func rect(_ rect: Rect) { drawing.path.addRect(rect, transform: state.transform.matrix) }
    func arc(_ arc: CanvasArc) { drawing.path.addArc(arc, transform: state.transform.matrix) }

    func stroke() {
        if let path: BrowserPath = pathToPaint() { draw(.strokePath(path, strokePaint, state.style.lineWidth)) }
    }

    func fill(rule: FillRule = .nonZero) {
        guard var path: BrowserPath = pathToPaint() else { return }
        path.fillRule = rule
        draw(.fillPath(path, fillPaint))
    }

    private func placed(_ point: Point) -> Point {
        return point.transformed(by: state.transform.matrix)
    }

    private func pathToPaint() -> BrowserPath? {
        return state.transform.matrix.inverted().map({ drawing.path.shape.transformed(by: $0) })
    }

    // MARK: - State

    func save() { drawing.save() }
    func restore() { drawing.restore() }

    func translate(x: CGFloat, y: CGFloat) { drawing.state.transform = state.transform.translated(x: x, y: y) }
    func scale(x: CGFloat, y: CGFloat) { drawing.state.transform = state.transform.scaled(x: x, y: y) }
    func rotate(radians: CGFloat) { drawing.state.transform = state.transform.rotated(by: radians) }
    func transform(_ matrix: AffineTransform) { drawing.state.transform = CanvasTransform(matrix: matrix).concatenating(state.transform) }
    func setTransform(_ matrix: AffineTransform) { drawing.state.transform = CanvasTransform(matrix: matrix) }
    func resetTransform() { drawing.state.transform = .identity }

    // MARK: - Styles

    func createGradient(kind: String, nums: [Double]) -> Int {
        switch (kind, nums.count) {
        case ("linear", 4):
            return gradients.add(.linear(start: Point(x: CGFloat(nums[0]), y: CGFloat(nums[1])), end: Point(x: CGFloat(nums[2]), y: CGFloat(nums[3]))))
        case ("radial", 6):
            return gradients.add(.radial(
                start: Point(x: CGFloat(nums[0]), y: CGFloat(nums[1])), startRadius: CGFloat(nums[2]), end: Point(x: CGFloat(nums[3]), y: CGFloat(nums[4])), endRadius: CGFloat(nums[5])
            ))
        default: return -1
        }
    }

    func addColorStop(id: Int, offset: Double, color: String) -> String {
        guard offset.isFinite, offset >= 0, offset <= 1 else { return "IndexSizeError" }
        guard BrowserColor.parse(color) != nil else { return "SyntaxError" }
        gradients.addStop(CanvasGradientStop(offset: offset, color: color), to: id)
        return ""
    }

    func style(_ key: String) -> String {
        switch key {
        case "fillStyle": return state.style.fillStyle.serialized
        case "strokeStyle": return state.style.strokeStyle.serialized
        case "font": return state.style.font.text
        case "lineWidth": return String(Double(state.style.lineWidth))
        default: return ""
        }
    }

    func setStyle(_ key: String, _ value: String, surroundingSize: CGFloat = 16) {
        switch key {
        case "fillStyle":
            if let paint: CanvasPaint = paint(from: value) { drawing.state.style.fillStyle = paint }
        case "strokeStyle":
            if let paint: CanvasPaint = paint(from: value) { drawing.state.style.strokeStyle = paint }
        case "font":
            if let font: CanvasFont = CanvasFont(value, surroundingSize: surroundingSize) { drawing.state.style.font = font }
        case "lineWidth":
            if let width: Double = Double(value), width.isFinite, width > 0 { drawing.state.style.lineWidth = CGFloat(width) }
        default: break
        }
    }

    private func paint(from value: String) -> CanvasPaint? {
        if value.hasPrefix(gradientMarker) {
            return Int(value.dropFirst(gradientMarker.count)).flatMap({ gradients[$0] }).map({ CanvasPaint.gradient($0) })
        }
        return BrowserColor.parse(value) == nil ? nil : .color(value)
    }
}
