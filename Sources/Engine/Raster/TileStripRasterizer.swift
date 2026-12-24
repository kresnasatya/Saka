import Foundation

enum TileStripRasterizer {
    static func render(_ strip: TileStrip, target: RasterTarget) -> (any BrowserImage)? {
        let size: Size = Size(width: strip.bounds.width, height: strip.bounds.height)
        return BitmapRenderer.render(size: size, target: target, { r in
            r.translateBy(x: -strip.bounds.left, y: -strip.bounds.top)
            for clip in strip.content.clips {
                r.clipRRect(clip.rect, radii: clip.radii)
            }
            for item in strip.content.items {
                item.execute(renderer: r)
            }
        })
    }
}
