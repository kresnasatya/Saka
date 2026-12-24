import Foundation

// MARK: - SVGDrawing

struct SVGDrawing: Sendable {
    struct Shape: Sendable {
        let path: BrowserPath
        let paint: RenderPaint
        let paintTransform: AffineTransform
        let clip: Int?
    }

    let size: Size
    let viewBox: SVGViewBox
    let shapes: [Shape]
    let clips: [[BrowserPath]]

    func draw(on renderer: any Renderer, in rect: Rect) {
        guard !viewBox.isEmpty, !rect.isEmpty else { return }
        renderer.saveState()
        renderer.clip(to: rect)
        viewBox.fit(on: renderer, to: rect)
        var active: Int? = nil
        for shape: Shape in shapes {
            if shape.clip != active {
                if active != nil { renderer.restoreState() }
                active = shape.clip
                if let active: Int {
                    renderer.saveState()
                    for path: BrowserPath in clips[active] { renderer.clip(to: path) }
                }
            }
            shape.draw(on: renderer)
        }
        if active != nil { renderer.restoreState() }
        renderer.restoreState()
    }
}

extension SVGDrawing.Shape {
    fileprivate func draw(on renderer: any Renderer) {
        guard paintTransform != .identity else {
            renderer.fillPath(path, paint: paint)
            return
        }
        renderer.saveState()
        renderer.concatenate(paintTransform)
        renderer.fillPath(path, paint: paint)
        renderer.restoreState()
    }
}

// MARK: - Natural size

extension SVGDrawing {
    private static let defaultSize: Size = Size(width: 300, height: 150)

    // SVG 2 §8.12 and CSS Images 3 §4.3.1: the sizing algorithm with a 300 x 150 default.
    static func naturalSize(width: CGFloat?, height: CGFloat?, viewBox: SVGViewBox?) -> Size {
        let ratio: CGFloat? = viewBox.flatMap({ (box: SVGViewBox) -> CGFloat? in
            box.isEmpty ? nil : box.area.width / box.area.height
        })
        switch (width, height, ratio) {
        case (let width?, let height?, _):
            return Size(width: width, height: height)
        case (let width?, nil, let ratio):
            return Size(width: width, height: ratio.map({ width / $0 }) ?? defaultSize.height)
        case (nil, let height?, let ratio):
            return Size(width: ratio.map({ height * $0 }) ?? defaultSize.width, height: height)
        case (nil, nil, let ratio?):
            let width: CGFloat = min(defaultSize.width, defaultSize.height * ratio)
            return Size(width: width, height: width / ratio)
        case (nil, nil, nil):
            return defaultSize
        }
    }
}
