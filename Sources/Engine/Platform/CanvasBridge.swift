import Foundation

// MARK: - CanvasBridge
final class CanvasBridge {
    private let engine: any ScriptEngine
    private let elementForHandle: @MainActor (Int) -> ElementRef?
    private let requestPaint: @MainActor () -> Void
    private let displayScale: @MainActor () -> CGFloat

    init(
        engine: any ScriptEngine,
        elementForHandle: @escaping @MainActor (Int) -> ElementRef?,
        requestPaint: @escaping @MainActor () -> Void,
        displayScale: @escaping @MainActor () -> CGFloat
    ) {
        self.engine = engine
        self.elementForHandle = elementForHandle
        self.requestPaint = requestPaint
        self.displayScale = displayScale
    }

    func register() {
        engine.define("_canvasContext", {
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

        engine.define("_canvasStyleGet", {
            [elementForHandle] (handle: Int, key: String) -> String in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return "" }
                return ctx.style(key)
            })
        })

        engine.define("_canvasStyleSet", {
            [elementForHandle] (handle: Int, key: String, value: String) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                ctx.setStyle(key, value)
            })
        })

        engine.define("_canvasRect", {
            [elementForHandle, requestPaint] (handle: Int, op: String, nums: [Double]) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                let rect: Rect = Rect(
                    left: CGFloat(nums[0]),
                    top: CGFloat(nums[1]),
                    right: CGFloat(nums[0] + nums[2]),
                    bottom: CGFloat(nums[1] + nums[3])
                )
                switch op {
                    case "fill": ctx.fillRect(rect)
                    case "clear": ctx.clearRect(rect)
                    case "stroke": ctx.strokeRect(rect)
                    default: break
                }
                requestPaint()
            })
        })

        engine.define("_canvasPath", {
            [elementForHandle, requestPaint] (handle: Int, op: String, nums: [Double]) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                switch op {
                    case "begin": ctx.beginPath()
                    case "move": ctx.moveTo(Point(x: CGFloat(nums[0]), y: CGFloat(nums[1])))
                    case "line": ctx.lineTo(Point(x: CGFloat(nums[0]), y: CGFloat(nums[1])))
                    default: break
                }
                requestPaint()
            })
        })

        engine.define("_canvasPaint", {
            [elementForHandle, requestPaint] (handle: Int, op: String) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                if op == "fill" { ctx.fill() } else { ctx.stroke() }
                requestPaint()
            })
        })

        engine.define("_canvasText", {
            [elementForHandle, requestPaint] (handle: Int, text: String, nums: [Double]) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                ctx.fillText(text, at: Point(x: CGFloat(nums[0]), y: CGFloat(nums[1])))
                requestPaint()
            })
        })

        engine.define("_canvasState", {
            [elementForHandle] (handle: Int, op: String) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return }
                if op == "save" { ctx.save() } else { ctx.restore() }
            })
        })

        engine.define("_canvasTransform", {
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

        engine.define("_canvasDrawImage", {
            [elementForHandle, requestPaint] (handle: Int, source: Int, mode: String, nums: [Double]) -> Void in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext,
                    let img = elementForHandle(source)?.image
                else { return }
                let width: CGFloat = CGFloat(img.width)
                let height: CGFloat = CGFloat(img.height)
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

        engine.define("_canvasCreateGradient", {
            [elementForHandle] (handle: Int, kind: String, nums: [Double]) -> Int in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return -1 }
                return ctx.createGradient(kind: kind, nums: nums)
            })
        })

        engine.define("_canvasGradientStop", {
            [elementForHandle] (handle: Int, id: Int, offset: Double, color: String) -> String in
            MainActor.assumeIsolated({
                guard let ctx = elementForHandle(handle)?.canvasContext else { return "" }
                return ctx.addColorStop(id: id, offset: offset, color: color)
            })
        })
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
