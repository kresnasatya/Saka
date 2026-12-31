import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct AnnouncementTests {
    private static let iframe: String = #"<iframe src="/inner"></iframe>"#

    @Test func anAlertInThePageAndOneInAnIframeAreBothAnnounced() async throws {
        try await open(Self.alert("page"), inner: Self.alert("frame")) { (listener: Listener) in
            try listener.requireSameNumber("div")
            #expect(listener.update() == ["New alert page", "New alert frame"])
            #expect(listener.update().isEmpty)
        }
    }

    @Test func aLiveRegionInAnIframeIsAnnouncedWhenItChanges() async throws {
        try await open(Self.region("page"), inner: Self.region("frame")) { (listener: Listener) in
            try listener.requireSameNumber("div")
            #expect(listener.update().isEmpty)
            #expect(listener.update().isEmpty)

            try listener.child.js.run(script: "test", code: "document.getElementById('it').setAttribute('aria-label', 'news')")
            #expect(listener.update() == ["news"])
            #expect(listener.update().isEmpty)
        }
    }

    @Test func aLiveRegionThatChangesWhileItsIframeIsHiddenIsAnnounced() async throws {
        try await open(Self.region("page"), inner: Self.region("frame")) { (listener: Listener) in
            _ = listener.update()
            listener.tab.rootFrame.js.run(script: "test", code: "document.querySelector('iframe').style.display = 'none'")
            #expect(listener.update().isEmpty)

            try listener.child.js.run(script: "test", code: "document.getElementById('it').setAttribute('aria-label', 'news')")
            listener.tab.rootFrame.js.run(script: "test", code: "document.querySelector('iframe').style.display = 'block'")
            #expect(listener.update() == ["news"])
        }
    }

    @Test func movingTheFocusIntoAnIframeIsAnnounced() async throws {
        try await open(Self.field("page"), inner: Self.field("frame")) { (listener: Listener) in
            try listener.requireSameNumber("input")
            listener.tab.rootFrame.js.run(script: "test", code: "document.getElementById('it').focus()")
            #expect(listener.update() == ["element focused page"])

            try listener.child.js.run(script: "test", code: "document.getElementById('it').focus()")
            #expect(listener.update() == ["element focused frame"])
        }
    }

    @Test func anAlertOfTheNextPageIsAnnounced() async throws {
        try await open(Self.alert("page"), inner: Self.alert("next")) { (listener: Listener) in
            _ = listener.update()
            listener.tab.rootFrame.js.run(script: "test", code: "location.href = '/inner'")
            try #require(await ScriptedSite.wait({ listener.tab.rootFrame.url.path == "/inner" && !listener.tab.isLoading }))
            #expect(listener.update() == ["New alert next"])
        }
    }

    @Test func anAlertIsNotRepeatedWhileTheNextPageLoads() async throws {
        try await open(Self.alert("page"), inner: Self.alert("frame")) { (listener: Listener) in
            _ = listener.update()
            listener.tab.rootFrame.replaceDOM(HTMLParser(body: Self.alert("next")).parse())
            listener.browser.updateAccessibility()
            #expect(listener.heard().isEmpty)
        }
    }

    @Test func readingOnGoesThroughTheIframeToTheEnd() async throws {
        try await open(Self.alert("page"), inner: Self.alert("frame")) { (listener: Listener) in
            try listener.requireSameNumber("div")
            _ = listener.update()
            for _ in 0..<3 { listener.browser.advanceAccessibility() }
            #expect(listener.heard() == ["page", "frame", "End of document"])
        }
    }

    @Test func hoveringFromThePageIntoAnIframeIsAnnounced() async throws {
        let style: String = "<style>body { margin: 0; } div { height: 50px; } iframe { display: block; }</style>"
        try await open(style + Self.alert("page"), inner: style + Self.alert("frame")) { (listener: Listener) in
            try listener.requireSameNumber("div")
            _ = listener.update()
            listener.hover(y: 20)
            #expect(listener.update() == ["Hit test page"])
            listener.hover(y: 75)
            #expect(listener.update() == ["Hit test frame"])
        }
    }

    // MARK: - Plain text

    @Test func anAlertIsAnnouncedWithTheTextInIt() async throws {
        try await open(#"<div role="alert"><b>Saved</b> <span>just now</span><p style="display: none">draft</p></div>"#) { (listener: Listener) in
            #expect(listener.update() == ["New alert Saved just now"])
            #expect(listener.update().isEmpty)
        }
    }

    @Test func anEmptyAlertIsAnnouncedOnceItHasText() async throws {
        try await open(#"<div role="alert" id="it"></div>"#) { (listener: Listener) in
            #expect(listener.update().isEmpty)
            #expect(listener.update(after: "it.textContent = 'Saved'") == ["New alert Saved"])
            #expect(listener.update(after: "it.textContent = 'Failed'") == ["New alert Failed"])
            #expect(listener.update(after: "it.textContent = ''").isEmpty)
            #expect(listener.update(after: "it.textContent = 'Failed'") == ["New alert Failed"])
        }
    }

    @Test func aHiddenAlertIsAnnouncedOnceItIsShown() async throws {
        try await open(#"<div role="alert" id="it" style="display: none">Saved</div>"#) { (listener: Listener) in
            #expect(listener.update().isEmpty)
            #expect(listener.update(after: "it.style.display = 'block'") == ["New alert Saved"])
            #expect(listener.update(after: "it.style.display = 'none'").isEmpty)
            #expect(listener.update(after: "it.style.display = 'block'") == ["New alert Saved"])
        }
    }

    @Test(arguments: ["polite", "assertive"])
    func aLiveRegionIsAnnouncedWhenTheTextInItChanges(live: String) async throws {
        try await open(#"<div aria-live="\#(live)" id="it"><p>one</p></div>"#) { (listener: Listener) in
            #expect(listener.update().isEmpty)
            #expect(listener.update(after: "it.firstChild.textContent = 'two'") == ["two"])
            #expect(listener.update().isEmpty)
        }
    }

    @Test func aLabelIsAnnouncedInPlaceOfTheText() async throws {
        try await open(#"<div role="alert" aria-label="label">text</div>"#) { (listener: Listener) in
            #expect(listener.update() == ["New alert label"])
        }
    }

    @Test func anAlertThatIsAlsoALiveRegionIsAnnouncedOnce() async throws {
        try await open(#"<div role="alert" aria-live="assertive" id="it">one</div>"#) { (listener: Listener) in
            #expect(listener.update() == ["New alert one"])
            #expect(listener.update(after: "it.textContent = 'two'") == ["New alert two"])
        }
    }

    @Test func thePageIsReadWithoutSayingTheTextOfAnAlertTwice() async throws {
        try await open(#"<div role="alert">Saved</div>"#) { (listener: Listener) in
            _ = listener.update()
            for _ in 0..<2 { listener.browser.advanceAccessibility() }
            #expect(listener.heard() == ["Saved", "End of document"])
        }
    }

    // MARK: - Helpers

    private static func alert(_ text: String) -> String {
        return #"<div role="alert" aria-label="\#(text)"></div>"#
    }

    private static func region(_ text: String) -> String {
        return #"<div id="it" aria-live="polite" aria-label="\#(text)"></div>"#
    }

    private static func field(_ text: String) -> String {
        return #"<input id="it" aria-label="\#(text)">"#
    }

    private func open(_ body: String, _ check: (Listener) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": "<!doctype html>" + body]).open({ (tab: BrowserTab) in
            try await check(Listener(browser: try #require(tab.browser), tab: tab))
        })
    }

    private func open(_ body: String, inner: String, _ check: (Listener) async throws -> Void) async throws {
        let site: ScriptedSite = ScriptedSite(files: ["/": "<!doctype html>" + body + Self.iframe, "/inner": "<!doctype html>" + inner])
        try await site.open({ (tab: BrowserTab) in
            try #require(await ScriptedSite.wait({ tab.allFrames.count == 2 && !tab.isLoading }))
            let listener: Listener = Listener(browser: try #require(tab.browser), tab: tab)
            try await check(listener)
        })
    }
}

// MARK: - Listener

@MainActor
private final class Listener {
    let browser: Browser
    let tab: BrowserTab
    private let voice: RecordingVoice = RecordingVoice(endsAtOnce: true)
    private var read: Int = 0

    init(browser: Browser, tab: BrowserTab) {
        self.browser = browser
        self.tab = tab
        browser.speech = SpeechQueue(synthesizer: voice)
        browser.accessibilityIsOn = true
    }

    var child: Frame {
        get throws {
            let root: Frame = tab.rootFrame
            return try #require(tab.allFrames.first(where: { $0 !== root }))
        }
    }

    func requireSameNumber(_ tag: String) throws {
        let ids: [NodeID] = tab.allFrames.compactMap({ (frame: Frame) -> NodeID? in frame.dom.descendants(of: frame.dom.root, tag: tag).first })
        try #require(ids.count == 2 && ids[0] == ids[1])
    }

    func update(after script: String) -> [String] {
        tab.rootFrame.js.run(script: "test", code: "{ const it = document.getElementById('it'); \(script); }")
        return update()
    }

    func update() -> [String] {
        tab.needsAccessibility = true
        tab.runAnimationFrame()
        browser.updateAccessibility()
        return heard()
    }

    func hover(y: CGFloat) {
        browser.handleHover(MouseInput(position: Point(x: 20, y: y)))
    }

    func heard() -> [String] {
        let new: [String] = voice.spoken.dropFirst(read).filter({ !$0.hasPrefix("Here the document") })
        read = voice.spoken.count
        return new
    }
}
