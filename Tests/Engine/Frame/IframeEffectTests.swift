import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// Every document numbers its nodes from 0, so an element of a page and one of an iframe can have the same number.
@Suite(.serialized)
@MainActor
struct IframeEffectTests {
    private static let fade: String = "@keyframes fade { from { opacity: 0.1; } to { opacity: 0.4; } } .fades { animation: 1s linear infinite alternate fade; }"
    private static let iframe: String = #"<iframe src="/inner"></iframe>"#

    @Test func aFadeInThePageLeavesTheIframeAlone() async throws {
        try await ShownEffects.open(
            Self.fade, #"<div class="box fades"></div>"# + Self.iframe, inner: (".half { opacity: 0.5; }", #"<div class="box half"></div>"#)
        ) { (page: ShownEffects) in
            let boxes: [NodeID] = page.tab.allFrames.compactMap({ (frame: Frame) -> NodeID? in frame.dom.descendants(of: frame.dom.root, tag: "div").first })
            try #require(boxes.count == 2 && boxes[0] == boxes[1])

            let shown: [[Double]] = try await page.nextOfAll(12).map({ $0.map(\.opacity) })

            #expect(shown.allSatisfy({ $0.contains(0.5) }), "the iframe did not keep its opacity: \(shown)")
            let fading: [Double] = shown.compactMap({ $0.first(where: { $0 != 0.5 }) })
            #expect(Set(fading).count > 3, "the page did not fade: \(shown)")
        }
    }

    // MARK: - Animations inside an iframe

    @Test func aFadeInAnIframeMoves() async throws {
        try await ShownEffects.open("", Self.iframe, inner: (Self.fade, #"<div class="box fades"></div>"#)) { (page: ShownEffects) in
            let shown: [[Double]] = try await page.nextOfAll(12).map({ $0.map(\.opacity) })
            #expect(Set(shown.compactMap(\.last)).count > 8, "the fade stands still: \(shown)")
        }
    }

    @Test func aMoveInAnIframeMoves() async throws {
        let slide: String = "@keyframes slide { from { transform: translate(0px, 0px); } to { transform: translate(120px, 0px); } } .slides { animation: 1s linear infinite alternate slide; }"
        try await ShownEffects.open("", Self.iframe, inner: (slide, #"<div class="box slides"></div>"#)) { (page: ShownEffects) in
            let shown: [[CGFloat]] = try await page.nextOfAll(12).map({ $0.map(\.translation.x) })
            #expect(Set(shown.compactMap(\.last)).count > 8, "the element stands still: \(shown)")
        }
    }

    @Test func fadesInThePageAndTheIframeShowTheirOwnValues() async throws {
        let bright: String = "@keyframes fade { from { opacity: 0.6; } to { opacity: 0.9; } } .fades { animation: 1s linear infinite alternate fade; }"
        try await ShownEffects.open(
            Self.fade, #"<div class="box fades"></div>"# + Self.iframe, inner: (bright, #"<div class="box fades"></div>"#)
        ) { (page: ShownEffects) in
            let shown: [[Double]] = try await page.nextOfAll(12).map({ $0.map(\.opacity) })
            let dark: [Double] = shown.compactMap({ $0.first(where: { $0 < 0.5 }) })
            let light: [Double] = shown.compactMap({ $0.first(where: { (0.5..<0.95).contains($0) }) })
            #expect(Set(dark).count > 8 && Set(light).count > 8, "\(shown)")
        }
    }

    @Test func aFadeInAnIframeGoesOnAfterTheIframeWasPaintedAgain() async throws {
        try await ShownEffects.open("", Self.iframe, inner: (Self.fade, #"<div class="box fades"></div><p id="text">text</p>"#)) { (page: ShownEffects) in
            _ = try await page.nextOfAll(3)
            let child: Frame = try #require(page.tab.allFrames.first(where: { $0 !== page.tab.rootFrame }))
            child.js.run(script: "test", code: "document.getElementById('text').style.color = 'red'")
            _ = try await page.nextOfAll(3)

            let shown: [[Double]] = try await page.nextOfAll(12).map({ $0.map(\.opacity) })
            #expect(Set(shown.compactMap(\.last)).count > 8, "the fade stopped: \(shown)")
        }
    }

    @Test func anIframeThatIsRemovedDuringItsFadeIsGone() async throws {
        try await ShownEffects.open("", Self.iframe, inner: (Self.fade, #"<div class="box fades"></div>"#)) { (page: ShownEffects) in
            _ = try await page.nextOfAll(3)
            page.run("document.querySelector('iframe').remove()")
            let shown: [[LayerEffect]] = try await page.nextOfAll(4)
            #expect(shown.last?.isEmpty == true)
            #expect(try #require(page.tab.browser).presentedFrame.content.placements.allSatisfy({ $0.effect == nil }))
        }
    }
}
