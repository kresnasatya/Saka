import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct MovedInlineBlockTests {
    // CSS 2.1 §9.2.4 and §16.2: a centered inline-block moves when its contents get wider.
    @Test(arguments: ["", "<b>x</b>"], ["width: 200px", "padding-left: 64px"])
    func aFieldInAMovedBoxIsLaidOut(positioned: String, change: String) throws {
        let page: LayoutTestPage = LayoutTestPage(
            html: "<div><bdi><input id=i>\(positioned)</bdi></div>",
            rules: "div { display: block; text-align: center; } bdi { display: inline-block; position: relative; } b { position: absolute; }"
        )
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        page.frame.js.run(script: "test", code: "document.getElementById('i').style.cssText = '\(change)'")
        page.frame.render()

        expectAllLayoutFieldsClean(page.tree)
        expectIncrementalMatchesFull(page)
    }
}
