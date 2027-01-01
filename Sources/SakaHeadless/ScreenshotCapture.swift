import Engine
import Platform
import Foundation
import ImageIO
import UniformTypeIdentifiers

@MainActor
func capture(_ browser: Browser, scale: CGFloat, to path: String) -> Bool {
    guard let image: any BrowserImage = renderImage(browser, scale: scale) else {
        return false
    }
    return savePNG(image, to: path)
}

@MainActor
private func renderImage(_ browser: Browser, scale: CGFloat) -> (any BrowserImage)? {
    let size: Size = browser.windowSize
    return BitmapRenderer.render(
        size: size,
        target: RasterTarget(scale: scale),
        backgroundColor: browser.canvasColor
    ) { renderer in
        guard let tab: BrowserTab = browser.activeTab else { return }
        renderer.saveState()
        ContentTransform(
            pageZoom: browser.pageZoom,
            scroll: browser.activeTabScroll
        ).apply(to: renderer)
        renderDisplayList(browser.drawList, renderer: renderer)
        renderer.restoreState()

        renderer.saveState()
        renderer.scaleBy(x: browser.pageZoom, y: browser.pageZoom)
        tab.scrollbarCommands(answer: { (commands: [DisplayOp]) -> Void in renderDisplayList(commands, renderer: renderer) })
        renderer.restoreState()
    }
}

private func savePNG(_ image: any BrowserImage, to path: String) -> Bool {
    guard let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return false }
    CGImageDestinationAddImage(dest, image.cgImage, nil)
    return CGImageDestinationFinalize(dest)
}
