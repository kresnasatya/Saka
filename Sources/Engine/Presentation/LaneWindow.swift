import Foundation

// MARK: - LaneWindow

struct LaneWindow {
    var size: Size = Size(width: WIDTH, height: HEIGHT)
    var display: DisplayInfo = DisplayInfo()
    var accessibility: AccessibilityBounds = AccessibilityBounds(hoveredBounds: nil, readBounds: nil)
}
