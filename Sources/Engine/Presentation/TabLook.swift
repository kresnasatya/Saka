import Foundation

// MARK: - TabLook

struct TabLook {
    var colors: PageColors = PageColors(preferences: ColorPreferences(prefersDark: false, usesForcedColors: false), canvasBackground: nil)
    var zoom: CGFloat = 1
}
