import Foundation
import Testing

@testable import Engine

@Suite struct ObjectFitTests {
    private static let box: Rect = Rect(left: 10, top: 20, right: 110, bottom: 70)

    @Test(arguments: [
        (ObjectFitKind.fill, box),
        (.contain, Rect(left: 35, top: 20, right: 85, bottom: 70)),
        (.cover, Rect(left: 10, top: -5, right: 110, bottom: 95)),
        (.none, Rect(left: 40, top: 25, right: 80, bottom: 65)),
        (.scaleDown, Rect(left: 40, top: 25, right: 80, bottom: 65)),
    ])
    func aSquareImageInAWideBox(fit: ObjectFitKind, expected: Rect) {
        let content: Rect = ObjectFit(box: Self.box, intrinsicWidth: 40, intrinsicHeight: 40, fit: fit).contentRect

        #expect(content == expected)
    }

    @Test func anImageWithoutASizeFillsTheBox() {
        #expect(ObjectFit(box: Self.box, intrinsicWidth: 0, intrinsicHeight: 0, fit: .contain).contentRect == Self.box)
    }
}
