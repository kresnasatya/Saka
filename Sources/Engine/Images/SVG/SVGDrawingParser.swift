import Foundation

// MARK: - SVGDrawingParser

struct SVGDrawingParser {
    private static let deepestClip: Int = 64

    private let document: SVGDocument
    private let styles: SVGStylesheet
    private var clips: [[BrowserPath]] = []
    private var shapes: [SVGDrawing.Shape] = []

    static func parse(_ data: Data) -> SVGDrawing? {
        guard let document: SVGDocument = try? SVGDocument(data) else { return nil }
        var parser: SVGDrawingParser = SVGDrawingParser(document: document, styles: SVGStylesheet(document))
        return parser.drawing()
    }

    private init(document: SVGDocument, styles: SVGStylesheet) {
        self.document = document
        self.styles = styles
    }

    private mutating func drawing() -> SVGDrawing {
        let root: [String: String] = document.elements[0].attributes
        let width: CGFloat? = SVGLength.pixels(root["width"])
        let height: CGFloat? = SVGLength.pixels(root["height"])
        let given: SVGViewBox? = SVGViewBox(root["viewBox"])
        let size: Size = SVGDrawing.naturalSize(width: width, height: height, viewBox: given)
        let viewBox: SVGViewBox = given ?? SVGViewBox(stretching: size)
        if width != 0, height != 0, !viewBox.isEmpty {
            readShapes(viewport: Size(width: viewBox.area.width, height: viewBox.area.height))
        }
        return SVGDrawing(size: size, viewBox: viewBox, shapes: shapes, clips: clips)
    }

    // MARK: - Shapes

    private mutating func readShapes(viewport: Size) {
        var groups: [SVGState?] = Array(repeating: nil, count: document.elements.count)
        for (index, element) in document.elements.enumerated() {
            let isGroup: Bool = index == 0 || element.name == "g"
            guard isGroup || SVGOutline.shapeNames.contains(element.name),
                let parent: SVGState = element.parent.map({ groups[$0] }) ?? SVGState()
            else { continue }
            let properties: [String: String] = styles.properties(of: index, in: document)
            guard let state: SVGState = clipped(parent.entering(properties), properties: properties, viewport: viewport),
                SVGTransformList.isDrawable(state.placement.transform)
            else { continue }
            if isGroup {
                groups[index] = state
            } else if var path: BrowserPath = SVGOutline.path(of: element.name, properties: properties, viewport: viewport) {
                path.fillRule = state.fill.rule
                append(path, state: state, viewport: viewport)
            }
        }
    }

    private mutating func append(_ path: BrowserPath, state: SVGState, viewport: Size) {
        let opacity: CGFloat = state.fill.opacity * state.opacity
        let placement: SVGPlacement = state.placement
        switch state.fill.paint {
        case .none, .inherit:
            return
        case .color(let color):
            appendColored(path, color: color.faded(by: opacity), placement: placement)
        case .server(let id, let fallback):
            guard let gradient: SVGGradient = SVGGradient(id: id, in: document, styles: styles) else {
                if let fallback: BrowserColor {
                    appendColored(path, color: fallback.faded(by: opacity), placement: placement)
                }
                return
            }
            guard let box: Rect = path.bounds else { return }
            switch gradient.fill(for: box, viewport: viewport, opacity: opacity) {
            case nil:
                return
            case .color(let color)?:
                appendColored(path, color: color, placement: placement)
            case .gradient(let gradient, let transform)?:
                guard let inverse: AffineTransform = transform.inverted() else { return }
                shapes.append(SVGDrawing.Shape(
                    path: path.transformed(by: inverse),
                    paint: .gradient(gradient),
                    paintTransform: transform.followed(by: placement.transform),
                    clip: placement.clip
                ))
            }
        }
    }

    private mutating func appendColored(_ path: BrowserPath, color: BrowserColor, placement: SVGPlacement) {
        guard color.alpha > 0 else { return }
        shapes.append(SVGDrawing.Shape(
            path: path.transformed(by: placement.transform),
            paint: .color(color),
            paintTransform: .identity,
            clip: placement.clip
        ))
    }

    // MARK: - Clipping

    // CSS Masking 1 §6.1: an empty clipping path clips the element away. Saka ignores a
    // reference it cannot resolve or build.
    private mutating func clipped(_ state: SVGState, properties: [String: String], viewport: Size) -> SVGState? {
        guard let id: String = properties["clip-path"].flatMap({ SVGReference($0)?.id }), let index: Int = document.ids[id],
            document.elements[index].name == "clipPath",
            let path: BrowserPath = clipPath(at: index, transform: state.placement.transform, viewport: viewport)
        else { return state }
        let outer: [BrowserPath] = state.placement.clip.map({ clips[$0] }) ?? []
        guard !path.elements.isEmpty, outer.count < Self.deepestClip else { return nil }
        var state: SVGState = state
        clips.append(outer + [path])
        state.placement.clip = clips.count - 1
        return state
    }

    private func clipPath(at index: Int, transform: AffineTransform, viewport: Size) -> BrowserPath? {
        let element: SVGDocument.Element = document.elements[index]
        guard element.attributes["clipPathUnits"] != "objectBoundingBox" else { return nil }
        let base: AffineTransform = SVGTransformList.parse(element.attributes["transform"]).followed(by: transform)
        var path: BrowserPath = BrowserPath()
        let children: [Int] = document.children(of: index)
        for child: Int in children {
            let shape: SVGDocument.Element = document.elements[child]
            guard SVGOutline.shapeNames.contains(shape.name) else { return nil }
            let properties: [String: String] = styles.properties(of: child, in: document)
            let placed: AffineTransform = SVGTransformList.parse(properties["transform"]).followed(by: base)
            guard SVGTransformList.isDrawable(placed) else { continue }
            if let outline: BrowserPath = SVGOutline.path(of: shape.name, properties: properties, viewport: viewport) {
                path.append(outline.transformed(by: placed))
                if children.count == 1 { path.fillRule = SVGFillStyle.rule(properties["clip-rule"]) ?? .nonZero }
            }
        }
        return path
    }
}
