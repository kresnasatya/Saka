import Foundation

// MARK: - DocumentData

struct DocumentData {
    var pageZoom: CGFloat
    var viewportHeight: CGFloat = 0
    var floats: FloatRegistry = FloatRegistry()
    var absolutes: AbsoluteRegistry = AbsoluteRegistry()
}
