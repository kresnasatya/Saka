import Foundation
import Testing

@testable import Engine

@Suite struct RectTests {

    // MARK: - Initialization
    @Test func initStoresEdges() {
        let r = Rect(left: 10, top: 20, right: 100, bottom: 80)
        #expect(r.left == 10)
        #expect(r.top == 20)
        #expect(r.right == 100)
        #expect(r.bottom == 80)
    }

    // MARK: - containsPoint inclusive left/top, exclusive right/bottom
    @Test func containsPointInsideRect() {
        let r = Rect(left: 0, top: 0, right: 100, bottom: 50)
        #expect(r.containsPoint(50, 25))
    }

    @Test func containsPointOnLeftEdge() {
        let r = Rect(left: 0, top: 0, right: 100, bottom: 50)
        #expect(r.containsPoint(0, 0))
    }

    @Test func containsPointOnRightEdge() {
        let r = Rect(left: 0, top: 0, right: 100, bottom: 50)
        #expect(!r.containsPoint(100, 25))
    }

    @Test func containsPointOutside() {
        let r = Rect(left: 0, top: 0, right: 100, bottom: 50)
        #expect(!r.containsPoint(200, 25))
    }

    // MARK: - origin and size
    @Test func originAndSizeBecomeEdges() {
        let r: Rect = Rect(origin: Point(x: 256, y: 10), size: Size(width: 256, height: 40))
        #expect(r == Rect(left: 256, top: 10, right: 512, bottom: 50))
    }

    @Test func sizeAndCentreAwayFromTheOrigin() {
        let r: Rect = Rect(left: 256, top: 10, right: 512, bottom: 50)
        #expect(r.width == 256)
        #expect(r.height == 40)
        #expect(r.midX == 384)
        #expect(r.midY == 30)
    }

    @Test func intersectionOfSeparateRectsIsEmpty() {
        let r: Rect = Rect(left: 0, top: 0, right: 100, bottom: 10).intersect(Rect(left: 200, top: 0, right: 300, bottom: 10))
        #expect(r.isEmpty)
        #expect(r.width == -100)
    }
}
