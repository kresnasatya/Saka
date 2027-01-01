@testable import Engine

// MARK: - FakeImage

final class FakeImage: BrowserImage {
    let width: Int
    let height: Int

    var nativeImage: AnyObject { self }

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    func cropped(to rect: Rect) -> (any BrowserImage)? {
        return FakeImage(width: Int(rect.right - rect.left), height: Int(rect.bottom - rect.top))
    }
}
