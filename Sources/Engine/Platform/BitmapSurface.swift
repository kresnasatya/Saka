// MARK: - BitmapSurface

public protocol BitmapSurface: AnyObject {
    var renderer: any Renderer { get }

    func makeImage() -> (any BrowserImage)?
}
