import Foundation

// MARK: - PageBox

struct PageBox {
    var viewportHeight: CGFloat = 0
    var margin: Size = PageBox.windowMargin

    static let windowMargin: Size = Size(width: HSTEP, height: VSTEP)
}
