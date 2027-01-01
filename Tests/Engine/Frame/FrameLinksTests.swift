import Testing

@testable import Engine
@testable import TestSupport
@testable import TestSupport

@Suite
@MainActor
struct FrameLinksTests {
    @Test func childFrameResolvesItsParentThroughTheTab() throws {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        let root: Frame = tab.rootFrame
        let iframe: NodeID = root.dom.createElement(tag: "iframe", attributes: [:])
        root.dom.append(iframe, to: root.dom.root)

        let child: Frame = Frame(
            tab: tab.content,
            parentID: root.links.id,
            element: iframe,
            frameWidth: 100,
            frameHeight: 50
        )

        #expect(tab.frame(child.links.id) === child)
        #expect(child.parentFrame === root)
        #expect(child.frameElement == iframe)
        #expect(child.windowID == child.links.id.raw)

        let iframeElement: ElementRef = try #require(root.dom.ref(iframe).element)
        root.dom.setFrame(child.links.id, of: iframe)
        #expect(iframeElement.frame === child)
        #expect(root.dom.side.embeds.frames[iframe] == child.links.id)
    }
}
