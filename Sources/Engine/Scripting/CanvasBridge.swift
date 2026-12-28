import Foundation

// MARK: - CanvasBridge
final class CanvasBridge {
    private let functions: any ScriptFunctions
    private let elementForHandle: @MainActor (Int) -> ElementRef?
    private let requestPaint: @MainActor () -> Void
    private let displayScale: @MainActor () -> CGFloat

    init(
        functions: any ScriptFunctions,
        elementForHandle: @escaping @MainActor (Int) -> ElementRef?,
        requestPaint: @escaping @MainActor () -> Void,
        displayScale: @escaping @MainActor () -> CGFloat
    ) {
        self.functions = functions
        self.elementForHandle = elementForHandle
        self.requestPaint = requestPaint
        self.displayScale = displayScale
    }

    func register() {
        registerReading()

        functions.define("_canvasContext", {
            [elementForHandle, displayScale] (handle: Int, type: String) -> Bool in
            guard type == "2d" else { return false }
            return MainActor.assumeIsolated({
                guard let el = elementForHandle(handle) else { return false }
                if el.canvasContext == nil {
                    let size: (width: CGFloat, height: CGFloat) = canvasContentSize(attributes: el.attributes)
                    el.canvasContext = CanvasRenderingContext2D(
                        width: size.width,
                        height: size.height,
                        scale: displayScale()
                    )
                }
                return el.canvasContext != nil
            })
        })

        functions.define("_canvasStyleGet", {
            [elementForHandle] (handle: Int, key: String) -> String in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return "" }
                return ctx.style(key)
            })
        })

        functions.define("_canvasStyleSet", {
            [elementForHandle] (handle: Int, key: String, value: String) -> Void in
            MainActor.assumeIsolated({
                guard let element = elementForHandle(handle), let ctx = element.canvasContext else { return }
                ctx.setStyle(key, value, surroundingSize: element.style.computed.text.font.size)
            })
        })

        functions.define("_canvasRect", {
            [elementForHandle, requestPaint] (handle: Int, op: String, nums: [Double]) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                let rect: Rect = Self.rect(nums)
                switch op {
                    case "fill": ctx.fillRect(rect)
                    case "clear": ctx.clearRect(rect)
                    case "stroke": ctx.strokeRect(rect)
                    default: break
                }
                requestPaint()
            })
        })

        functions.define("_canvasPath", {
            [elementForHandle] (handle: Int, op: String, nums: [Double]) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                let points: [Point] = stride(from: 0, to: nums.count - 1, by: 2).map({ Point(x: CGFloat(nums[$0]), y: CGFloat(nums[$0 + 1])) })
                switch op {
                    case "begin": ctx.beginPath()
                    case "close": ctx.closePath()
                    case "move": ctx.moveTo(points[0])
                    case "line": ctx.lineTo(points[0])
                    case "quadratic": ctx.quadraticCurveTo(points[1], control: points[0])
                    case "bezier": ctx.bezierCurveTo(points[2], control1: points[0], control2: points[1])
                    case "rect": ctx.rect(Self.rect(nums))
                    case "arc", "arcBack":
                        if let arc: CanvasArc = CanvasArc(nums, isCounterclockwise: op == "arcBack") { ctx.arc(arc) }
                    default: break
                }
            })
        })

        functions.define("_canvasPaint", {
            [elementForHandle, requestPaint] (handle: Int, op: String) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                switch op {
                    case "fill": ctx.fill()
                    case "fillEvenOdd": ctx.fill(rule: .evenOdd)
                    default: ctx.stroke()
                }
                requestPaint()
            })
        })

        functions.define("_canvasText", {
            [elementForHandle, requestPaint] (handle: Int, op: String, text: String, nums: [Double]) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                let point: Point = Point(x: CGFloat(nums[0]), y: CGFloat(nums[1]))
                if op == "stroke" { ctx.strokeText(text, at: point) } else { ctx.fillText(text, at: point) }
                requestPaint()
            })
        })

        functions.define("_canvasState", {
            [elementForHandle] (handle: Int, op: String) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                if op == "save" { ctx.save() } else { ctx.restore() }
            })
        })

        functions.define("_canvasTransform", {
            [elementForHandle] (handle: Int, op: String, nums: [Double]) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                switch op {
                    case "translate": ctx.translate(x: CGFloat(nums[0]), y: CGFloat(nums[1]))
                    case "scale": ctx.scale(x: CGFloat(nums[0]), y: CGFloat(nums[1]))
                    case "rotate": ctx.rotate(radians: CGFloat(nums[0]))
                    case "transform": ctx.transform(CanvasBridge.affine(nums))
                    case "setTransform": ctx.setTransform(CanvasBridge.affine(nums))
                    case "reset": ctx.resetTransform()
                    default: break
                }
            })
        })

        functions.define("_canvasDrawImage", {
            [elementForHandle, requestPaint] (handle: Int, source: Int, mode: String, nums: [Double]) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext,
                    let img = elementForHandle(source)?.pageImage
                else { return }
                let width: CGFloat = CGFloat(img.image.width)
                let height: CGFloat = CGFloat(img.image.height)
                let sourceRect: Rect?
                let dest: Rect
                switch mode {
                    case "at":
                        sourceRect = nil
                        dest = Rect(
                            left: CGFloat(nums[0]),
                            top: CGFloat(nums[1]),
                            right: CGFloat(nums[0]) + width,
                            bottom: CGFloat(nums[1]) + height
                        )
                    case "scale":
                        sourceRect = nil
                        dest = Rect(
                            left: CGFloat(nums[0]),
                            top: CGFloat(nums[1]),
                            right: CGFloat(nums[0] + nums[2]),
                            bottom: CGFloat(nums[1] + nums[3])
                        )
                    case "crop":
                        sourceRect = Rect(
                            left: CGFloat(nums[0]),
                            top: CGFloat(nums[1]),
                            right: CGFloat(nums[0] + nums[2]),
                            bottom: CGFloat(nums[1] + nums[3])
                        )
                        dest = Rect(
                            left: CGFloat(nums[4]),
                            top: CGFloat(nums[5]),
                            right: CGFloat(nums[4] + nums[6]),
                            bottom: CGFloat(nums[5] + nums[7])
                        )
                    default: return
                }
                ctx.drawImage(img, source: sourceRect, dest: dest)
                requestPaint()
            })
        })

        functions.define("_canvasCreateGradient", {
            [elementForHandle] (handle: Int, kind: String, nums: [Double]) -> Int in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return -1 }
                return ctx.createGradient(kind: kind, nums: nums)
            })
        })

        functions.define("_canvasGradientStop", {
            [elementForHandle] (handle: Int, id: Int, offset: Double, color: String) -> String in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return "" }
                return ctx.addColorStop(id: id, offset: offset, color: color)
            })
        })
    }

    // MARK: - Reading

    private func registerReading() {
        functions.define("_canvasMatrix", {
            [elementForHandle] (handle: Int) -> [Double] in
            MainActor.assumeIsolated({
                let matrix: AffineTransform = elementForHandle(handle)?.canvasContext?.transform.matrix ?? .identity
                return [matrix.m11, matrix.m12, matrix.m21, matrix.m22, matrix.tX, matrix.tY].map({ Double($0) })
            })
        })

        functions.define("_canvasTextMetrics", {
            [elementForHandle] (handle: Int, text: String) -> [Double] in
            MainActor.assumeIsolated({ elementForHandle(handle)?.canvasContext?.measureText(text).numbers ?? [] })
        })

        functions.define("_canvasIsClean", {
            [elementForHandle] (handle: Int) -> Bool in
            MainActor.assumeIsolated({ elementForHandle(handle)?.canvasContext?.status.isOriginClean ?? true })
        })

        functions.define("_canvasPixels", {
            [elementForHandle] (handle: Int, area: [Int]) -> [Double] in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext, ctx.status.isOriginClean else { return [] }
                return ctx.pixels(PixelArea(left: area[0], top: area[1], width: area[2], height: area[3])).map({ Double($0) })
            })
        })

        functions.define("_canvasPutPixels", {
            [elementForHandle, requestPaint] (handle: Int, area: [Int], pixels: [Double]) -> Void in
            MainActor.assumeIsolated({
                elementForHandle(handle)?.canvasContext?.putPixels(pixels.map({ UInt32($0) }), in: PixelArea(left: area[0], top: area[1], width: area[2], height: area[3]))
                requestPaint()
            })
        })

        functions.define("_canvasDataURL", {
            [elementForHandle] (handle: Int, type: String, quality: Double) -> String in
            MainActor.assumeIsolated({ elementForHandle(handle).map({ Self.dataURL(of: $0, type: type, quality: quality) }) ?? "data:," })
        })
    }

    // HTML §4.12.5.5: a canvas that was never drawn on is a transparent image.
    @MainActor
    private static func dataURL(of canvas: ElementRef, type: String, quality: Double) -> String {
        let size: (width: CGFloat, height: CGFloat) = canvasContentSize(attributes: canvas.attributes)
        let isJPEG: Bool = type.lowercased() == "image/jpeg"
        let encoding: ImageEncoding = isJPEG ? .jpeg(quality: (0...1).contains(quality) ? quality : 0.92) : .png
        guard size.width > 0, size.height > 0,
            let context: CanvasRenderingContext2D = canvas.canvasContext ?? CanvasRenderingContext2D(width: size.width, height: size.height, scale: 1), context.status.isOriginClean,
            let data: Data = context.encoded(as: encoding)
        else { return "data:," }
        return "data:image/\(isJPEG ? "jpeg" : "png");base64,\(data.base64EncodedString())"
    }

    private static func rect(_ nums: [Double]) -> Rect {
        return Rect(left: CGFloat(nums[0]), top: CGFloat(nums[1]), right: CGFloat(nums[0] + nums[2]), bottom: CGFloat(nums[1] + nums[3]))
    }

    private static func affine(_ nums: [Double]) -> AffineTransform {
        AffineTransform(
            m11: CGFloat(nums[0]),
            m12: CGFloat(nums[1]),
            m21: CGFloat(nums[2]),
            m22: CGFloat(nums[3]),
            tX: CGFloat(nums[4]),
            tY: CGFloat(nums[5])
        )
    }
}
