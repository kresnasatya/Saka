import Foundation

// MARK: - FontFace

public protocol FontFace: AnyObject, Sendable {
    var size: CGFloat { get }
    var metrics: FontMetrics { get }
    var xHeight: CGFloat { get }

    func advance(of text: String) -> CGFloat
    func caretOffsets(_ text: String) -> [CGFloat]
    func inkBounds(of text: String) -> Rect
    func outline(of text: String) -> BrowserPath
    func isEqual(to other: any FontFace) -> Bool
}

// MARK: - FontMetrics

public struct FontMetrics: Sendable {
    let ascent: CGFloat
    let descent: CGFloat
    let leading: CGFloat

    package init(ascent: CGFloat, descent: CGFloat, leading: CGFloat) {
        self.ascent = ascent
        self.descent = descent
        self.leading = leading
    }
}
