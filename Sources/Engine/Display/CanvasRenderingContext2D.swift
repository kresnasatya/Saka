import Foundation

// MARK: - CanvasRenderingContext2D
final class CanvasRenderingContext2D {
    private(set) var width: CGFloat
    private(set) var height: CGFloat

    private var surface: any BitmapSurface
    private(set) var scale: CGFloat
    private var commands: [CanvasCommand] = []
    private(set) var revision: UInt64 = 0
    private var path: BrowserPath = BrowserPath()

    private var state: CanvasState = CanvasRenderingContext2D.defaultState()
    private var stateStack: [CanvasState] = []
    private var gradients: [Int: CanvasGradient] = [:]
    private var nextGradientID: Int = 1

    init?(width: CGFloat, height: CGFloat, scale: CGFloat) {
        guard let surface: any BitmapSurface = Self.makeSurface(width: width, height: height, scale: scale) else { return nil }

        self.width = width
        self.height = height
        self.scale = scale
        self.surface = surface
    }

    private static func makeSurface(width: CGFloat, height: CGFloat, scale: CGFloat) -> (any BitmapSurface)? {
        return PlatformServices.backend.makeBitmapSurface(
            size: CGSize(width: width, height: height), target: RasterTarget(scale: scale)
        )
    }

    private static func defaultState() -> CanvasState {
        CanvasState(
            style: CanvasStyle(
                fillStyle: CanvasPaint.color("black"),
                strokeStyle: CanvasPaint.color("black"),
                font: "16px serif",
                lineWidth: 1
            ),
            transform: .identity
        )
    }

    func setScale(_ newScale: CGFloat) {
        guard abs(newScale - scale) > 0.001 else { return }
        guard let next: any BitmapSurface = Self.makeSurface(width: width, height: height, scale: newScale) else { return }
        scale = newScale
        surface = next
        revision += 1
        for command in commands {
            command.draw(on: surface.renderer)
        }
    }

    func resize(width: CGFloat, height: CGFloat) {
        guard width != self.width || height != self.height else { return }
        guard let next: any BitmapSurface = Self.makeSurface(width: width, height: height, scale: scale) else { return }
        self.width = width
        self.height = height
        surface = next
        commands.removeAll()
        path = BrowserPath()
        stateStack.removeAll()
        state = Self.defaultState()
        revision += 1
    }

    func image() -> (any BrowserImage)? {
        surface.makeImage()
    }

    func fillRect(_ rect: Rect) {
        revision += 1
        if state.transform.isIdentity, coversWholeCanvas(rect) && state.style.fillStyle.isOpaque {
            commands.removeAll()
        }
        let command: CanvasCommand = CanvasCommand(
            transform: state.transform,
            op: .fillRect(rect, state.style.fillStyle)
        )
        commands.append(command)
        command.draw(on: surface.renderer)
    }

    func clearRect(_ rect: Rect) {
        revision += 1
        if state.transform.isIdentity, coversWholeCanvas(rect) {
            commands.removeAll()
        }
        let command: CanvasCommand = CanvasCommand(
            transform: state.transform,
            op: .clearRect(rect)
        )
        commands.append(command)
        command.draw(on: surface.renderer)
    }

    func strokeRect(_ rect: Rect) {
        revision += 1
        let command: CanvasCommand = CanvasCommand(
            transform: state.transform,
            op: .strokeRect(rect, state.style.strokeStyle, state.style.lineWidth)
        )
        commands.append(command)
        command.draw(on: surface.renderer)
    }

    func fillText(_ text: String, at point: Point) {
        revision += 1
        let command: CanvasCommand = CanvasCommand(
            transform: state.transform,
            op: .fillText(text, point, state.style.fillStyle, canvasFont())
        )
        commands.append(command)
        command.draw(on: surface.renderer)
    }

    func beginPath() {
        path = BrowserPath()
    }

    func moveTo(_ point: Point) {
        path.move(to: point)
    }

    func lineTo(_ point: Point) {
        path.addLine(to: point)
    }

    func stroke() {
        revision += 1
        let command: CanvasCommand = CanvasCommand(
            transform: state.transform,
            op: .strokePath(path, state.style.strokeStyle, state.style.lineWidth)
        )
        commands.append(command)
        command.draw(on: surface.renderer)
    }

    func fill() {
        revision += 1
        let command: CanvasCommand = CanvasCommand(
            transform: state.transform,
            op: .fillPath(path, state.style.fillStyle)
        )
        commands.append(command)
        command.draw(on: surface.renderer)
    }

    func drawImage(_ image: any BrowserImage, source: Rect?, dest: Rect) {
        let cropped: (any BrowserImage)?
        if let source: Rect = source {
            cropped = image.cropped(to: source.cgRect)
        } else {
            cropped = image
        }
        guard let cropped: any BrowserImage = cropped else { return }

        revision += 1
        let command: CanvasCommand = CanvasCommand(
            transform: state.transform,
            op: .drawImage(cropped, dest)
        )
        commands.append(command)
        command.draw(on: surface.renderer)
    }

    func save() {
        stateStack.append(state)
    }

    func restore() {
        guard let previous: CanvasState = stateStack.popLast() else { return }
        state = previous
    }

    func translate(x: CGFloat, y: CGFloat) {
        state.transform = state.transform.translated(x: x, y: y)
    }

    func scale(x: CGFloat, y: CGFloat) {
        state.transform = state.transform.scaled(x: x, y: y)
    }

    func rotate(radians: CGFloat) {
        state.transform = state.transform.rotated(by: radians)
    }

    func transform(_ matrix: AffineTransform) {
        state.transform = CanvasTransform(matrix: matrix).concatenating(state.transform)
    }

    func setTransform(_ matrix: AffineTransform) {
        state.transform = CanvasTransform(matrix: matrix)
    }

    func resetTransform() {
        state.transform = .identity
    }

    func createGradient(kind: String, nums: [Double]) -> Int {
        let shape: BrowserGradient.Shape
        switch kind {
            case "linear":
                guard nums.count == 4 else { return -1 }
                shape = .linear(
                    start: Point(x: CGFloat(nums[0]), y: CGFloat(nums[1])),
                    end: Point(x: CGFloat(nums[2]), y: CGFloat(nums[3]))
                )
            case "radial":
                guard nums.count == 6 else { return -1 }
                shape = .radial(
                    start: Point(x: CGFloat(nums[0]), y: CGFloat(nums[1])),
                    startRadius: CGFloat(nums[2]),
                    end: Point(x: CGFloat(nums[3]), y: CGFloat(nums[4])),
                    endRadius: CGFloat(nums[5])
                )
            default: return -1
        }

        let id: Int = nextGradientID
        nextGradientID += 1
        gradients[id] = CanvasGradient(id: id, shape: shape)
        return id
    }

    func addColorStop(id: Int, offset: Double, color: String) -> String {
        guard offset.isFinite, offset >= 0, offset <= 1 else { return "IndexSizeError" }
        guard BrowserColor.parse(color) != nil else { return "SyntaxError"}
        gradients[id]?.addStop(CanvasGradientStop(offset: offset, color: color))
        return ""
    }

    func style(_ key: String) -> String {
        switch key {
            case "fillStyle": return state.style.fillStyle.serialized
            case "strokeStyle": return state.style.strokeStyle.serialized
            case "font": return state.style.font
            case "lineWidth": return String(Double(state.style.lineWidth))
            default: return ""
        }
    }

    func setStyle(_ key: String, _ value: String) {
        switch key {
            case "fillStyle":
                if let paint: CanvasPaint = paint(from: value) { state.style.fillStyle = paint }
            case "strokeStyle":
                if let paint: CanvasPaint = paint(from: value) { state.style.strokeStyle = paint }
            case "font": state.style.font = value
            case "lineWidth": state.style.lineWidth = CGFloat(Double(value) ?? Double(state.style.lineWidth))
            default: break

        }
    }

    private func paint(from value: String) -> CanvasPaint? {
        if value.hasPrefix(gradientMarker) {
            guard let id: Int = Int(value.dropFirst(gradientMarker.count)),
                let gradient: CanvasGradient = gradients[id]
            else { return nil }
            return .gradient(gradient)
        }
        if BrowserColor.parse(value) != nil { return .color(value) }
        return nil
    }

    private func coversWholeCanvas(_ rect: Rect) -> Bool {
        let epsilon: CGFloat = 0.5
        return rect.left <= epsilon && rect.top <= epsilon
            && rect.right >= width - epsilon && rect.bottom >= height - epsilon
    }

    private func canvasFont() -> BrowserFont {
        let size: Double = Double(state.style.font.prefix(while: { $0.isNumber })) ?? 10
        return getFont(size: Int(size), weight: "normal", style: "roman", family: "serif")
    }
}
