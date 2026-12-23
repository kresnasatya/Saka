import Foundation

// MARK: - BrowserImage

public protocol BrowserImage: AnyObject, Sendable {
    var width: Int { get }
    var height: Int { get }
    var nativeImage: AnyObject { get }

    func cropped(to rect: CGRect) -> (any BrowserImage)?
}
