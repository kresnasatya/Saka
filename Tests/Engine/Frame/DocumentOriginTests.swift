import Testing

@testable import Engine
@testable import TestSupport

// HTML §7.1.1
@Suite(.serialized)
@MainActor
struct DocumentOriginTests {
    @Test func localFilesInTwoTabsAreStrangers() {
        let one: LayoutTestPage = Self.localPage()
        let other: LayoutTestPage = Self.localPage()
        #expect(one.frame.origin.isSameOrigin(as: one.frame.origin))
        #expect(!one.frame.origin.isSameOrigin(as: other.frame.origin))
    }

    @Test func theNextLocalFileIsAStranger() {
        let page: LayoutTestPage = Self.localPage()
        let left: DocumentOrigin = page.frame.origin
        page.frame.replaceDOM(HTMLParser(body: "<p>next</p>").parse())
        #expect(!page.frame.origin.isSameOrigin(as: left))
    }

    @Test func aBlankFrameHasTheOriginOfItsPage() throws {
        let page: LayoutTestPage = Self.localPage("<iframe></iframe>")
        page.frame.syncIframes()
        let child: Frame = try #require(page.tab.allFrames.first(where: { $0 !== page.frame }))
        #expect(child.origin.isSameOrigin(as: page.frame.origin))
    }

    @Test func aSandboxedBlankFrameHasItsOwn() throws {
        let page: LayoutTestPage = Self.localPage("<iframe sandbox></iframe>")
        page.frame.syncIframes()
        let child: Frame = try #require(page.tab.allFrames.first(where: { $0 !== page.frame }))
        #expect(!child.origin.isSameOrigin(as: page.frame.origin))
    }

    private static func localPage(_ html: String = "<p>file</p>") -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: "")
        page.frame.setURL(WebURL("file:///tmp/a.html"))
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }
}
