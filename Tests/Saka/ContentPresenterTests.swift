import Foundation
import QuartzCore
import Testing

@testable import Engine
@testable import Saka
@testable import TestSupport

@Suite(.timeLimit(.minutes(1)))
struct ContentPresenterTests {
    private static let scale: ContentScale = ContentScale(display: 2, page: 1.1)
    private static let tile: Rect = TileGrid(scale: scale).frame(for: TileIndex(row: 1, col: 2))
    private static let scrollbar: Rect = Rect(left: 390, top: 20, right: 398, bottom: 120)

    @Test func tileAwayFromTheOriginLandsOnItsFrame() async throws {
        let layer: CALayer = try await Self.present(effect: nil).tile

        #expect(Self.isClose(layer.frame, x: 256 / 1.1, y: 128 / 1.1, width: 128 / 1.1, height: 128 / 1.1))
        #expect(layer.contentsRect == CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    @Test func clippedLayerShowsOnlyTheVisiblePart() async throws {
        let clip: Rect = Rect(
            left: Self.tile.midX, top: Self.tile.top - 50, right: Self.tile.right + 50, bottom: Self.tile.bottom + 50
        )
        let layer: CALayer = try await Self.present(effect: LayerEffect(clipRect: clip)).tile

        #expect(Self.isClose(layer.frame, x: 320 / 1.1, y: 128 / 1.1, width: 64 / 1.1, height: 128 / 1.1))
        #expect(Self.isClose(layer.contentsRect, x: 0.5, y: 0, width: 0.5, height: 1))
        #expect(layer.masksToBounds)
    }

    @Test(arguments: [
        Rect(left: 0, top: 0, right: 10, bottom: 10),
        Rect(left: 300, top: 0, right: 200, bottom: 500),
    ])
    func layerOutsideItsClipHasNoArea(clip: Rect) async throws {
        let layer: CALayer = try await Self.present(effect: LayerEffect(clipRect: clip)).tile

        #expect(layer.frame.isEmpty)
    }

    @Test func scrollbarKeepsItsWidthAndHeight() async throws {
        let bar: CALayer = try await Self.present(effect: nil).scrollbar

        #expect(bar.frame == CGRect(x: 390, y: 20, width: 8, height: 100))
    }

    private static func present(effect: LayerEffect?) async throws -> (tile: CALayer, scrollbar: CALayer) {
        let content: CALayer = CALayer()
        let bar: CALayer = CALayer()
        bar.isHidden = true
        let trace: URL = FileManager.default.temporaryDirectory.appendingPathComponent("presenter-\(UUID().uuidString).trace")
        defer { try? FileManager.default.removeItem(at: trace) }
        let presenter: ContentPresenter = ContentPresenter(
            contentLayer: content, scrollbarLayer: bar, measure: MeasureTime(path: trace.path)
        )
        let placement: LayerPlacement = LayerPlacement(
            key: .tile(zIndex: 0, col: 2, row: 1), image: makeTestImage(width: 256, height: 256), frame: tile, effect: effect
        )
        let frame: PresentedFrame = PresentedFrame(
            content: RenderedContent(placements: [placement], usesSublayers: true),
            viewport: PresentedViewport(
                contentOffset: ContentOffset(scroll: 0),
                scale: scale,
                canvasColor: BrowserColor(cssName: "white"),
                scrollbar: (frame: scrollbar, color: BrowserColor(cssName: "gray"))
            )
        )
        presenter.setViewSize(Size(width: 400, height: 300))
        presenter.enqueue(frame)
        while bar.frame.isEmpty {
            try await Task.sleep(for: .milliseconds(2))
        }
        return (tile: try #require(content.sublayers?.first), scrollbar: bar)
    }

    private static func isClose(_ rect: CGRect, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) -> Bool {
        abs(rect.minX - x) < 1e-6 && abs(rect.minY - y) < 1e-6
            && abs(rect.width - width) < 1e-6 && abs(rect.height - height) < 1e-6
    }
}
