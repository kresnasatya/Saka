import CoreGraphics
import Engine

// MARK: - Size conversions

extension Size {
    public init(cgSize: CGSize) {
        self.init(width: cgSize.width, height: cgSize.height)
    }
}
