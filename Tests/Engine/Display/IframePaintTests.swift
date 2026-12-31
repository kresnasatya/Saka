import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct IframePaintTests {
    private static let rules: String = "<style>body { margin: 0 } .far { height: 5000px } .up { transform: translate(0px, -4900px) }</style>"
    private static let iframe: String = #"<iframe id="f" width="300" height="150" src="/inner"></iframe>"#

    @Test func anIframeFarDownThePageShowsItsContents() async throws {
        try await Self.open(body: #"<div class="far"></div>"# + Self.iframe, inner: "<p>inside</p>") { page in
            #expect(!Self.texts(page).contains("inside"))
            Self.scroll(page.tab.rootFrame, to: 4500)
            #expect(Self.texts(page).contains("inside"))
        }
    }

    @Test func aScrolledIframeShowsWhatItIsScrolledTo() async throws {
        try await Self.open(body: Self.iframe, inner: #"<p>first</p><div class="far"></div><p>last</p>"#) { page in
            #expect(Self.texts(page).contains("first"))
            #expect(!Self.texts(page).contains("last"))
            Self.scroll(page.child, to: page.child.maxScroll)
            #expect(!Self.texts(page).contains("first"))
            #expect(Self.texts(page).contains("last"))
        }
    }

    @Test func whatIsFarInsideAFarIframeIsLeftOut() async throws {
        let inner: String = #"<p>first</p><div class="far"></div><p>last</p>"#
        try await Self.open(body: #"<div class="far"></div>"# + Self.iframe + #"<div class="far"></div>"#, inner: inner) { page in
            Self.scroll(page.tab.rootFrame, to: 4500)
            #expect(Self.texts(page).contains("first"))
            #expect(!Self.texts(page).contains("last"))
        }
    }

    @Test(arguments: ["", "display: block"])
    func anIframeThatATransformMovesIntoViewShowsItsContents(style: String) async throws {
        let moved: String = #"<iframe class="up" style="\#(style)" width="300" height="150" src="/inner"></iframe>"#
        try await Self.open(body: #"<div class="far"></div>"# + moved, inner: "<p>inside</p>") { page in
            #expect(Self.texts(page).contains("inside"))
        }
    }

    @Test func whatFollowsAnIframeStillPaints() async throws {
        try await Self.open(body: #"<div class="far"></div>"# + Self.iframe + "<p>after</p>", inner: "<p>inside</p>") { page in
            Self.scroll(page.tab.rootFrame, to: 4500)
            #expect(Self.texts(page).contains("after"))
        }
    }

    @Test func anIframeInsideAScrolledIframeShowsItsContents() async throws {
        let inner: String = #"<div class="far"></div><iframe width="200" height="80" src="/deep"></iframe>"#
        try await Self.open(body: #"<div class="far"></div>"# + Self.iframe, inner: inner, deep: "<p>deepest</p>") { page in
            Self.scroll(page.tab.rootFrame, to: 4500)
            Self.scroll(page.child, to: page.child.maxScroll)
            #expect(Self.texts(page).contains("deepest"))
        }
    }

    // MARK: - Fixture

    private static func open(body: String, inner: String, deep: String = "", _ check: (IframePage) throws -> Void) async throws {
        let files: [String: String] = ["/": document(body), "/inner": document(inner), "/deep": document(deep)]
        try await IframePage.open(.sameOrigin, files: files) { page in
            let count: Int = deep.isEmpty ? 2 : 3
            try #require(await ScriptedSite.wait({ page.tab.allFrames.count == count && !page.tab.isLoading }))
            page.tab.rootFrame.settleLayout()
            for frame: Frame in page.tab.allFrames where frame !== page.tab.rootFrame { frame.settleLayout() }
            try check(page)
        }
    }

    private static func document(_ body: String) -> String {
        return "<html><head>\(rules)</head><body>\(body)</body></html>"
    }

    private static func scroll(_ frame: Frame, to offset: CGFloat) {
        frame.scrollTo(offset: offset)
        #expect(frame.scroll == offset)
    }

    private static func texts(_ page: IframePage) -> [String] {
        let root: Frame = page.tab.rootFrame
        root.setNeedsPaint()
        root.paint()
        return root.displayList.compactMap({ (op: DisplayOp) -> String? in
            if case .text(let text, _, _, _) = op { return text }
            return nil
        })
    }
}
