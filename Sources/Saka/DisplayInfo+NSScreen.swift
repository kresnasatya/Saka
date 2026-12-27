import AppKit
import Engine
import Platform

// MARK: - DisplayInfo from AppKit

extension DisplayInfo {
    init(_ screen: NSScreen) {
        let space: CGColorSpace? = screen.colorSpace?.cgColorSpace
        self.init(
            scale: screen.backingScaleFactor,
            colorSpace: space.map({ .display(CGDisplayProfile($0)) }) ?? .sRGB,
            size: Size(width: screen.frame.width, height: screen.frame.height),
            availableSize: Size(width: screen.visibleFrame.width, height: screen.visibleFrame.height)
        )
    }
}
