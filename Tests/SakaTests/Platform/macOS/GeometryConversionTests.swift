import CoreGraphics
import Testing

@testable import Engine
@testable import Platform

@Suite struct GeometryConversionTests {
    @Test func rectBecomesOriginAndSize() {
        let rect: Rect = Rect(left: 10, top: 20, right: 60, bottom: 80)

        #expect(rect.cgRect == CGRect(x: 10, y: 20, width: 50, height: 60))
    }

    @Test func cgRectBecomesEdges() {
        let cgRect: CGRect = CGRect(x: 5, y: 15, width: 40, height: 30)

        #expect(Rect(cgRect: cgRect) == Rect(left: 5, top: 15, right: 45, bottom: 45))
    }

    @Test func pointKeepsItsCoordinates() {
        #expect(Point(x: 3, y: -7).cgPoint == CGPoint(x: 3, y: -7))
    }

    @Test func cgSizeKeepsWidthAndHeight() {
        #expect(Size(cgSize: CGSize(width: 800, height: 600)) == Size(width: 800, height: 600))
    }
}
