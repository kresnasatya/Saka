// MARK: - BitmapSurface

public protocol BitmapSurface: AnyObject {
    var renderer: any Renderer { get }

    func makeImage() -> (any BrowserImage)?
    func readPixels(_ area: PixelArea) -> [UInt32]
}
