import Foundation

struct TileGrid: Equatable, Sendable {
    let scale: ContentScale

    var devicePixels: CGFloat { RasterLayer.tileSize * scale.display }

    var size: CGFloat { RasterLayer.tileSize / scale.page }

    func frame(for index: TileIndex) -> Rect {
        return Rect(
            origin: Point(x: CGFloat(index.col) * size, y: CGFloat(index.row) * size),
            size: Size(width: size, height: size)
        )
    }
}
