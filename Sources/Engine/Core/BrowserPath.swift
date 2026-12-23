import Foundation

// MARK: - BrowserPath

public struct BrowserPath: Equatable, Sendable {
    package enum Element: Equatable, Sendable {
        case move(to: Point)
        case line(to: Point)
        case curve(to: Point, control1: Point, control2: Point)
        case close
    }

    package private(set) var elements: [Element] = []

    init() {}

    init(rect: Rect) {
        elements = [
            .move(to: Point(x: rect.left, y: rect.top)),
            .line(to: Point(x: rect.right, y: rect.top)),
            .line(to: Point(x: rect.right, y: rect.bottom)),
            .line(to: Point(x: rect.left, y: rect.bottom)),
            .close,
        ]
    }

    mutating func move(to point: Point) {
        elements.append(.move(to: point))
    }

    mutating func addLine(to point: Point) {
        elements.append(.line(to: point))
    }

    mutating func addCurve(to point: Point, control1: Point, control2: Point) {
        elements.append(.curve(to: point, control1: control1, control2: control2))
    }

    mutating func closeSubpath() {
        elements.append(.close)
    }
}
