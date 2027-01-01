import Foundation
import Testing

@testable import Engine
@testable import RealPlatformSupport
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TogglePaintTests {
    private static let black: BrowserColor = BrowserColor(cssName: "black")
    private static let white: BrowserColor = BrowserColor(cssName: "white")

    @Test func aRadioIsACircle() throws {
        let (pixels, box): (PagePixels, Rect) = try Self.draw("type=\"radio\"")
        #expect(box.right - box.left == 40 && box.bottom - box.top == 40)
        #expect(pixels.matches(Self.white, x: box.left + 20, y: box.top + 20))
        #expect(pixels.matches(Self.black, x: box.left + 0.5, y: box.top + 20))
        #expect(!pixels.matches(Self.black, x: box.left + 1, y: box.top + 1))
        #expect(pixels.isClear(x: box.left + 1, y: box.top + 1))
    }

    @Test func aCheckedRadioHasADot() throws {
        let (pixels, box): (PagePixels, Rect) = try Self.draw("type=\"Radio\" checked")
        #expect(pixels.matches(Self.black, x: box.left + 20, y: box.top + 20))
        #expect(pixels.matches(Self.white, x: box.left + 6, y: box.top + 20))
    }

    @Test(arguments: ["checkbox", "radio", "CHECKBOX"])
    func itsValueIsNotShown(type: String) throws {
        let page: LayoutTestPage = Self.page("type=\"\(type)\" value=\"yes\"")
        let texts: [String] = page.frame.displayList.compactMap({ (op: DisplayOp) -> String? in
            guard case .text(let text, _, _, _) = op else { return nil }
            return text
        })
        #expect(!texts.contains("yes"))
    }

    // MARK: - Helpers

    private static func page(_ attributes: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: "<p><input id=\"i\" \(attributes)></p>", rules: "html { width: 600px } p { display: block } input { width: 40px; height: 40px; background-color: lightblue }")
        page.frame.setNeedsPaint()
        page.frame.paint()
        return page
    }

    private static func draw(_ attributes: String) throws -> (PagePixels, Rect) {
        let page: LayoutTestPage = page(attributes)
        let input: ElementRef = try #require(page.firstElement(id: "i"))
        let box: Rect = page.tree.selfRect(try #require(page.firstEmbedID(in: input)))
        return (PagePixels(page.frame.displayList, width: 700, height: 200), box)
    }
}
