import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScreenTests {
    private static let sizes: String = "[screen.width, screen.height, screen.availWidth, screen.availHeight].join()"
    private static let display: DisplayInfo = DisplayInfo(size: Size(width: 1440, height: 900), availableSize: Size(width: 1440, height: 789.6))

    @Test func itHasTheSizesOfTheDisplay() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let browser: Browser = try #require(tab.browser)
            browser.display = Self.display
            #expect(tab.rootFrame.js.evaluate(Self.sizes) == "1440,900,1440,790")
            browser.display.size = Size(width: 1920, height: 1080)
            #expect(tab.rootFrame.js.evaluate("[screen.width, screen.height].join()") == "1920,1080")
        }
    }

    @Test(arguments: IframePage.Child.allCases)
    func aFrameSeesTheSameDisplay(child: IframePage.Child) async throws {
        try await IframePage.open(child) { page in
            try #require(page.tab.browser).display = Self.display
            #expect(page.inner.evaluate(Self.sizes) == "1440,900,1440,790")
        }
    }

    @Test func withoutAWindowItStillHasASize() {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        #expect(JSRuntime(frame: page.frame).evaluate(Self.sizes) == "800,600,800,600")
    }

    @Test func withoutAFrameTheSizesAreZero() {
        #expect(runtime().evaluate(Self.sizes) == "0,0,0,0")
    }

    @Test func theColorDepthIsNotKnown() {
        #expect(runtime().evaluate("[screen.colorDepth, screen.pixelDepth].join()") == "24,24")
    }

    @Test func itIsOneReadOnlyObject() {
        #expect(runtime().evaluate("""
            var before = screen; screen.width = 5;
            [window.screen === before, screen instanceof Screen, screen.width !== 5, Object.prototype.toString.call(screen), Object.keys(screen).length, 'width' in screen].join()
        """) == "true,true,true,[object Screen],0,true")
    }

    @Test(arguments: ["new Screen()", "Screen.prototype.width", "Object.create(screen).colorDepth"])
    func wrongUsesThrow(code: String) {
        #expect(runtime().evaluate("var thrown = 'none'; try { \(code); } catch (error) { thrown = error.name; } thrown") == "TypeError")
    }

    @Test func aPageCanReplaceIt() {
        #expect(runtime().evaluate("screen = 5; [screen, window.screen].join()") == "5,5")
    }

    private func runtime() -> JSRuntime {
        return JSRuntime(frame: LayoutTestPage(html: "<p>x</p>", rules: "").frame)
    }
}
