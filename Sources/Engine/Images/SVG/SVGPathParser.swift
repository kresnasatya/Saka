import Foundation

// MARK: - SVGPathParser

struct SVGPathParser {
    private var scanner: SVGNumberScanner
    private var pen: SVGPathPen = SVGPathPen()

    // SVG 2 §9.5.4: an error ends the path after its last correct segment.
    static func parse(_ data: String) -> BrowserPath {
        var parser: SVGPathParser = SVGPathParser(scanner: SVGNumberScanner(data))
        parser.run()
        return parser.pen.path
    }

    private init(scanner: SVGNumberScanner) {
        self.scanner = scanner
    }

    private mutating func run() {
        var isFirst: Bool = true
        while let command: Command = nextCommand() {
            if isFirst, command.kind != UInt8(ascii: "m") { return }
            isFirst = false
            guard draw(command) else { return }
        }
    }

    // MARK: - Commands

    private struct Command {
        var kind: UInt8
        let isRelative: Bool
    }

    private mutating func nextCommand() -> Command? {
        scanner.skipWhitespace()
        guard let byte: UInt8 = scanner.byte() else { return nil }
        return Command(kind: byte | 0x20, isRelative: byte & 0x20 != 0)
    }

    // SVG 2 §9.3.3: further coordinate pairs after a moveto are linetos.
    private mutating func draw(_ command: Command) -> Bool {
        if command.kind == UInt8(ascii: "z") {
            pen.close()
            return true
        }
        var segment: Command = command
        repeat {
            scanner.skipWhitespace()
            guard append(segment) else { return false }
            if segment.kind == UInt8(ascii: "m") { segment.kind = UInt8(ascii: "l") }
        } while scanner.skipSeparator() || scanner.isAtNumber
        return true
    }

    private mutating func append(_ segment: Command) -> Bool {
        let origin: Point = segment.isRelative ? pen.current : .zero
        switch segment.kind {
        case UInt8(ascii: "m"):
            guard let end: Point = point(from: origin) else { return false }
            pen.move(to: end)
        case UInt8(ascii: "l"):
            guard let end: Point = point(from: origin) else { return false }
            pen.line(to: end)
        case UInt8(ascii: "h"):
            guard let x: CGFloat = scanner.number() else { return false }
            pen.line(to: Point(x: origin.x + x, y: pen.current.y))
        case UInt8(ascii: "v"):
            guard let y: CGFloat = scanner.number() else { return false }
            pen.line(to: Point(x: pen.current.x, y: origin.y + y))
        case UInt8(ascii: "c"):
            guard let control1: Point = point(from: origin), let control2: Point = nextPoint(from: origin),
                let end: Point = nextPoint(from: origin)
            else { return false }
            pen.cubic(to: end, control1: control1, control2: control2)
        case UInt8(ascii: "s"):
            guard let control2: Point = point(from: origin), let end: Point = nextPoint(from: origin) else { return false }
            pen.cubic(to: end, control1: pen.smoothCubicControl, control2: control2)
        case UInt8(ascii: "q"):
            guard let control: Point = point(from: origin), let end: Point = nextPoint(from: origin) else { return false }
            pen.quadratic(to: end, control: control)
        case UInt8(ascii: "t"):
            guard let end: Point = point(from: origin) else { return false }
            pen.quadratic(to: end, control: pen.smoothQuadraticControl)
        case UInt8(ascii: "a"):
            guard let arc: SVGArc = arc(), let end: Point = nextPoint(from: origin) else { return false }
            pen.arc(arc, to: end)
        default:
            return false
        }
        return true
    }

    // MARK: - Operands

    private mutating func point(from origin: Point) -> Point? {
        guard let x: CGFloat = scanner.number() else { return nil }
        scanner.skipSeparator()
        guard let y: CGFloat = scanner.number() else { return nil }
        return Point(x: origin.x + x, y: origin.y + y)
    }

    private mutating func nextPoint(from origin: Point) -> Point? {
        scanner.skipSeparator()
        return point(from: origin)
    }

    private mutating func arc() -> SVGArc? {
        guard let radii: Point = point(from: .zero) else { return nil }
        scanner.skipSeparator()
        guard let degrees: CGFloat = scanner.number() else { return nil }
        scanner.skipSeparator()
        guard let isLarge: Bool = scanner.flag() else { return nil }
        scanner.skipSeparator()
        guard let isClockwise: Bool = scanner.flag() else { return nil }
        return SVGArc(
            radii: Size(width: abs(radii.x), height: abs(radii.y)),
            rotation: degrees * .pi / 180,
            isLarge: isLarge,
            isClockwise: isClockwise
        )
    }
}
