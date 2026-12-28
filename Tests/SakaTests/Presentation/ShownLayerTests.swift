import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite
struct ShownLayerTests {
    private static let frame: Rect = Rect(left: 0, top: 256, right: 256, bottom: 512)

    @Test func reusedTileKeepsTheLayerOnScreen() {
        let image: any BrowserImage = makeTestImage(width: 4, height: 4)
        #expect(Self.shown(image).canStay(for: Self.placement(image), scale: 2))
    }

    @Test func redrawnTileNeedsItsOwnLayer() {
        let shown: ShownLayer = Self.shown(makeTestImage(width: 4, height: 4))
        #expect(!shown.canStay(for: Self.placement(makeTestImage(width: 4, height: 4)), scale: 2))
    }

    @Test func deferredBindIsNotAShownImage() {
        let shown: ShownLayer = ShownLayer(
            image: nil,
            frame: Self.frame,
            scale: 2,
            isVisibleWithoutEffect: true
        )
        #expect(!shown.canStay(for: Self.placement(makeTestImage(width: 4, height: 4)), scale: 2))
    }

    @Test func movedTileNeedsItsOwnLayer() {
        let image: any BrowserImage = makeTestImage(width: 4, height: 4)
        let moved: LayerPlacement = LayerPlacement(
            key: .tile(zIndex: 0, col: 0, row: 1),
            image: image,
            frame: Self.frame.translated(dx: 0, dy: 16)
        )
        #expect(!Self.shown(image).canStay(for: moved, scale: 2))
    }

    @Test(arguments: [(1e-10, true), (0.5, false)])
    func onlyRoundingNoiseCountsAsTheSamePlace(offset: CGFloat, stays: Bool) {
        let image: any BrowserImage = makeTestImage(width: 4, height: 4)
        let moved: LayerPlacement = LayerPlacement(
            key: .tile(zIndex: 0, col: 0, row: 1),
            image: image,
            frame: Self.frame.translated(dx: offset, dy: 0)
        )
        #expect(Self.shown(image).canStay(for: moved, scale: 2) == stays)
    }

    @Test func resizedTileNeedsItsOwnLayer() {
        let image: any BrowserImage = makeTestImage(width: 4, height: 4)
        let taller: LayerPlacement = LayerPlacement(
            key: .tile(zIndex: 0, col: 0, row: 1),
            image: image,
            frame: Rect(left: 0, top: 256, right: 256, bottom: 513)
        )
        #expect(!Self.shown(image).canStay(for: taller, scale: 2))
    }

    @Test func scaleChangeNeedsItsOwnLayer() {
        let image: any BrowserImage = makeTestImage(width: 4, height: 4)
        #expect(!Self.shown(image).canStay(for: Self.placement(image), scale: 1))
    }

    @Test func hiddenOrEffectLayerCannotStay() {
        let image: any BrowserImage = makeTestImage(width: 4, height: 4)
        let shown: ShownLayer = ShownLayer(
            image: image.nativeImage,
            frame: Self.frame,
            scale: 2,
            isVisibleWithoutEffect: false
        )
        #expect(!shown.canStay(for: Self.placement(image), scale: 2))
    }

    @Test func stagedEffectCannotStay() {
        let image: any BrowserImage = makeTestImage(width: 4, height: 4)
        let faded: LayerPlacement = LayerPlacement(
            key: .tile(zIndex: 0, col: 0, row: 1),
            image: image,
            frame: Self.frame,
            effect: LayerEffect(opacity: 0.5)
        )
        #expect(!Self.shown(image).canStay(for: faded, scale: 2))
    }

    private static func shown(_ image: any BrowserImage) -> ShownLayer {
        return ShownLayer(image: image.nativeImage, frame: frame, scale: 2, isVisibleWithoutEffect: true)
    }

    private static func placement(_ image: any BrowserImage) -> LayerPlacement {
        return LayerPlacement(key: .tile(zIndex: 0, col: 0, row: 1), image: image, frame: frame)
    }
}
