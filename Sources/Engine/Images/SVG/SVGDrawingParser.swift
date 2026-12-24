import Foundation

// MARK: - SVGDrawingParser

struct SVGDrawingParser {
    private var scanner: XMLTagScanner
    private var fills: [BrowserColor?] = []
    private var shapes: [SVGDrawing.Shape] = []

    static func parse(_ data: Data) -> SVGDrawing? {
        var parser: SVGDrawingParser = SVGDrawingParser(scanner: XMLTagScanner(data))
        return try? parser.drawing()
    }

    private init(scanner: XMLTagScanner) {
        self.scanner = scanner
    }

    private mutating func drawing() throws -> SVGDrawing {
        guard case .start("svg", let root)? = try scanner.next() else { throw XMLTagScanner.Malformed() }
        fills.append(SVGFill.resolve(root, inherited: SVGFill.initial))
        try readShapes()

        let viewBox: SVGViewBox? = SVGViewBox(root["viewBox"])
        let width: CGFloat? = SVGLength.pixels(root["width"])
        let height: CGFloat? = SVGLength.pixels(root["height"])
        let size: Size = SVGDrawing.naturalSize(width: width, height: height, viewBox: viewBox)
        let isHidden: Bool = width == 0 || height == 0
        return SVGDrawing(size: size, viewBox: viewBox ?? SVGViewBox(stretching: size), shapes: isHidden ? [] : shapes)
    }

    private mutating func readShapes() throws {
        while let tag: XMLTag = try scanner.next() {
            guard case .start(let name, let attributes) = tag else {
                fills.removeLast()
                continue
            }
            let fill: BrowserColor? = SVGFill.resolve(attributes, inherited: fills.last ?? nil)
            switch name {
            case "g":
                fills.append(fill)
            case "path":
                if let fill: BrowserColor, let data: String = attributes["d"] {
                    shapes.append(SVGDrawing.Shape(path: SVGPathParser.parse(data), color: fill))
                }
                try skipElement()
            default:
                try skipElement()
            }
        }
    }

    private mutating func skipElement() throws {
        var depth: Int = 1
        while depth > 0, let tag: XMLTag = try scanner.next() {
            depth += tag == .end ? -1 : 1
        }
    }
}
