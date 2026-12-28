import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite struct CanvasRenderingTests {
    private static let size: CGFloat = 40
    private static let red: BrowserColor = BrowserColor(red: 1, green: 0, blue: 0)
    private static let blue: BrowserColor = BrowserColor(red: 0, green: 0, blue: 1)

    @Test func laterTransformsApplyInsideEarlierOnes() throws {
        let pixels: PagePixels = try Self.draw({ context in
            context.translate(x: 10, y: 0)
            context.scale(x: 2, y: 2)
            context.fillRect(Rect(left: 0, top: 0, right: 5, bottom: 5))
        })
        #expect(pixels.isClear(x: 8, y: 5))
        #expect(pixels.matches(Self.red, x: 12, y: 5))
        #expect(pixels.matches(Self.red, x: 18, y: 8))
        #expect(pixels.isClear(x: 22, y: 5))
    }

    @Test func positiveRotationTurnsClockwise() throws {
        let pixels: PagePixels = try Self.draw({ context in
            context.translate(x: 20, y: 0)
            context.rotate(radians: .pi / 2)
            context.fillRect(Rect(left: 0, top: 0, right: 30, bottom: 10))
        })
        #expect(pixels.matches(Self.red, x: 15, y: 25))
        #expect(pixels.isClear(x: 25, y: 5))
        #expect(pixels.isClear(x: 15, y: 35))
    }

    @Test func restoreAndResetUndoTransforms() throws {
        let pixels: PagePixels = try Self.draw({ context in
            context.save()
            context.translate(x: 20, y: 20)
            context.restore()
            context.fillRect(Rect(left: 0, top: 0, right: 5, bottom: 5))
            context.translate(x: 20, y: 20)
            context.resetTransform()
            context.fillRect(Rect(left: 30, top: 0, right: 35, bottom: 5))
        })
        #expect(pixels.matches(Self.red, x: 2, y: 2))
        #expect(pixels.matches(Self.red, x: 32, y: 2))
        #expect(pixels.isClear(x: 22, y: 22))
    }

    @Test func filledPathKeepsTheShapeItHadWhenDrawn() throws {
        let pixels: PagePixels = try Self.draw({ context in
            context.beginPath()
            context.moveTo(Point(x: 0, y: 0))
            context.lineTo(Point(x: 20, y: 0))
            context.lineTo(Point(x: 0, y: 20))
            context.fill()
            context.lineTo(Point(x: 40, y: 40))
            context.setScale(2)
        })
        #expect(pixels.matches(Self.red, x: 4, y: 4))
        #expect(pixels.isClear(x: 16, y: 16))
        #expect(pixels.isClear(x: 25, y: 30))
    }

    @Test func lineWithoutAStartingPointDrawsNothing() throws {
        let pixels: PagePixels = try Self.draw({ context in
            context.setStyle("lineWidth", "10")
            context.beginPath()
            context.lineTo(Point(x: 20, y: 20))
            context.stroke()
        })
        #expect(pixels.isClear(x: 10, y: 10))
        #expect(pixels.isClear(x: 20, y: 20))
    }

    @Test func strokeIsCenteredOnThePath() throws {
        let pixels: PagePixels = try Self.draw({ context in
            context.setStyle("lineWidth", "10")
            context.beginPath()
            context.moveTo(Point(x: 0, y: 20))
            context.lineTo(Point(x: 40, y: 20))
            context.stroke()
        })
        #expect(pixels.matches(Self.red, x: 20, y: 16))
        #expect(pixels.matches(Self.red, x: 20, y: 23))
        #expect(pixels.isClear(x: 20, y: 12))
        #expect(pixels.isClear(x: 20, y: 28))
    }

    @Test func gradientRunsFromStartToEnd() throws {
        let pixels: PagePixels = try Self.draw({ context in
            let id: Int = context.createGradient(kind: "linear", nums: [0, 0, 40, 0])
            _ = context.addColorStop(id: id, offset: 0, color: "red")
            _ = context.addColorStop(id: id, offset: 1, color: "blue")
            context.setStyle("fillStyle", "\(gradientMarker)\(id)")
            context.fillRect(Rect(left: 0, top: 0, right: 40, bottom: 40))
        })
        #expect(pixels.matches(Self.red, x: 1, y: 20))
        #expect(pixels.matches(Self.blue, x: 38, y: 20))
    }

    @Test func gradientCanFillAStroke() throws {
        let pixels: PagePixels = try Self.draw({ context in
            let id: Int = context.createGradient(kind: "linear", nums: [0, 0, 40, 0])
            _ = context.addColorStop(id: id, offset: 0, color: "red")
            _ = context.addColorStop(id: id, offset: 1, color: "blue")
            context.setStyle("strokeStyle", "\(gradientMarker)\(id)")
            context.setStyle("lineWidth", "10")
            context.beginPath()
            context.moveTo(Point(x: 0, y: 20))
            context.lineTo(Point(x: 40, y: 20))
            context.stroke()
        })
        #expect(pixels.matches(Self.red, x: 1, y: 20))
        #expect(pixels.matches(Self.blue, x: 38, y: 20))
        #expect(pixels.isClear(x: 20, y: 10))
    }

    @Test func radialGradientSpreadsFromItsCenter() throws {
        let pixels: PagePixels = try Self.draw({ context in
            let id: Int = context.createGradient(kind: "radial", nums: [20, 20, 0, 20, 20, 20])
            _ = context.addColorStop(id: id, offset: 1, color: "blue")
            _ = context.addColorStop(id: id, offset: 0, color: "red")
            context.setStyle("fillStyle", "\(gradientMarker)\(id)")
            context.fillRect(Rect(left: 0, top: 0, right: 40, bottom: 40))
        })
        #expect(pixels.matches(Self.red, x: 20, y: 20))
        #expect(pixels.matches(Self.blue, x: 1, y: 1))
    }

    @Test func gradientWithOneStopDrawsNothing() throws {
        let pixels: PagePixels = try Self.draw({ context in
            let id: Int = context.createGradient(kind: "linear", nums: [0, 0, 40, 0])
            _ = context.addColorStop(id: id, offset: 0, color: "red")
            context.setStyle("fillStyle", "\(gradientMarker)\(id)")
            context.fillRect(Rect(left: 0, top: 0, right: 40, bottom: 40))
        })
        #expect(pixels.isClear(x: 20, y: 20))
    }

    @Test func clearRectErasesInsideTheTransform() throws {
        let pixels: PagePixels = try Self.draw({ context in
            context.fillRect(Rect(left: 0, top: 0, right: 40, bottom: 40))
            context.translate(x: 20, y: 20)
            context.clearRect(Rect(left: 0, top: 0, right: 10, bottom: 10))
        })
        #expect(pixels.isClear(x: 25, y: 25))
        #expect(pixels.matches(Self.red, x: 10, y: 10))
        #expect(pixels.matches(Self.red, x: 35, y: 35))
    }

    @Test func resizeStartsWithAnEmptyCanvas() throws {
        let context: CanvasRenderingContext2D = try Self.context()
        context.fillRect(Rect(left: 0, top: 0, right: 40, bottom: 40))
        context.resize(width: 20, height: 10)
        let image = try #require(context.image())
        #expect(image.width == 20)
        #expect(image.height == 10)
        let page: Rect = Rect(left: 0, top: 0, right: 20, bottom: 10)
        let pixels: PagePixels = PagePixels([.image(image: image, rendering: .auto, rect: page, version: 0)], width: 20, height: 10)
        #expect(pixels.isClear(x: 5, y: 5))
    }

    @Test func canvasWithoutAreaHasNoContext() {
        #expect(CanvasRenderingContext2D(width: 0, height: 40, scale: 1) == nil)
    }

    @Test func drawImageUsesOnlyTheSourceArea() throws {
        let source: CanvasRenderingContext2D = try Self.context()
        source.setStyle("fillStyle", "blue")
        source.fillRect(Rect(left: 0, top: 0, right: 40, bottom: 20))
        source.setStyle("fillStyle", "red")
        source.fillRect(Rect(left: 0, top: 20, right: 40, bottom: 40))
        let image = try #require(source.image())

        let pixels: PagePixels = try Self.draw({ context in
            context.drawImage(
                PageImage(image: image, isReadable: true),
                source: Rect(left: 0, top: 20, right: 10, bottom: 30),
                dest: Rect(left: 0, top: 0, right: 20, bottom: 20)
            )
        })
        #expect(pixels.matches(Self.red, x: 5, y: 5))
        #expect(pixels.matches(Self.red, x: 15, y: 15))
        #expect(pixels.isClear(x: 25, y: 25))
    }

    @Test func drawImageOutsideTheSourceDrawsNothing() throws {
        let source: CanvasRenderingContext2D = try Self.context()
        source.fillRect(Rect(left: 0, top: 0, right: 40, bottom: 40))
        let image = try #require(source.image())

        let pixels: PagePixels = try Self.draw({ context in
            context.drawImage(
                PageImage(image: image, isReadable: true),
                source: Rect(left: 100, top: 100, right: 110, bottom: 110),
                dest: Rect(left: 0, top: 0, right: 20, bottom: 20)
            )
        })
        #expect(pixels.isClear(x: 10, y: 10))
    }

    // MARK: - Helpers

    private static func context() throws -> CanvasRenderingContext2D {
        return try #require(CanvasRenderingContext2D(width: size, height: size, scale: 1))
    }

    private static func draw(_ body: (CanvasRenderingContext2D) -> Void) throws -> PagePixels {
        let context: CanvasRenderingContext2D = try Self.context()
        context.setStyle("fillStyle", "red")
        context.setStyle("strokeStyle", "red")
        body(context)
        let image = try #require(context.image())
        let page: Rect = Rect(left: 0, top: 0, right: size, bottom: size)
        return PagePixels([.image(image: image, rendering: .auto, rect: page, version: 0)], width: 40, height: 40)
    }
}
