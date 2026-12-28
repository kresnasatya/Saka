import Foundation

// MARK: - DocumentData

struct DocumentData {
    var pageZoom: CGFloat
    var page: PageBox = PageBox()
    var floats: FloatRegistry = FloatRegistry()
    var absolutes: AbsoluteRegistry = AbsoluteRegistry()
}
