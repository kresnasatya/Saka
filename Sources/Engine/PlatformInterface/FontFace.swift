import Foundation

// MARK: - FontFace

public protocol FontFace: AnyObject, Sendable {
    var size: CGFloat { get }
    var metrics: FontMetrics { get }
    var xHeight: CGFloat { get }

    func advance(of text: String) -> CGFloat
    func caretOffsets(_ text: String) -> [CGFloat]
    func isEqual(to other: any FontFace) -> Bool
}

// MARK: - FontMetrics

public struct FontMetrics: Sendable {
    let ascent: CGFloat
    let descent: CGFloat
    let leading: CGFloat
}
