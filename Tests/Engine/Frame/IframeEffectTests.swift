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
}
