import Engine
import CoreGraphics

// MARK: - CGDisplayProfile

public final class CGDisplayProfile: DisplayProfile {
    let colorSpace: CGColorSpace

    public init(_ colorSpace: CGColorSpace) {
        self.colorSpace = colorSpace
    }
}

extension BrowserColorSpace {
    private static let cgSRGB: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    var cgColorSpace: CGColorSpace {
        switch self {
        case .sRGB: return Self.cgSRGB
        case .display(let profile): return (profile as! CGDisplayProfile).colorSpace
        }
    }
}
