import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScreenOrientationTests {
    private static let turned: DisplayInfo = DisplayInfo(size: Size(width: 1080, height: 1920))
    private static let state: String = "[screen.orientation.type, screen.orientation.angle].join()"

    @Test func aWideScreenIsLandscape() {
        #expect(value(of: Self.state) == "landscape-primary,0")
        #expect(value(of: "[screen.orientation === screen.orientation, screen.orientation instanceof ScreenOrientation, screen.orientation instanceof EventTarget, String(screen.orientation), Object.keys(screen.orientation).length].join()") == "true,true,true,[object ScreenOrientation],0")
    }

    @Test(arguments: ["new ScreenOrientation()", "ScreenOrientation.prototype.type", "Object.create(screen.orientation).angle", "ScreenOrientation.prototype.unlock.call({})"])
    func wrongUsesThrow(code: String) {
        #expect(value(of: "var thrown = 'none'; try { \(code); } catch (error) { thrown = error.name; } thrown") == "TypeError")
    }

    @Test func aTurnedScreenIsToldToThePageAndItsFrames() async throws {
        try await open { browser, tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var seen = [], inner = document.querySelector('iframe').contentWindow;
                screen.orientation.onchange = function (event) { seen.push(this === screen.orientation, event.isTrusted, \(Self.state)); };
                inner.screen.orientation.addEventListener('change', function () { seen.push('inner', inner.screen.orientation.type); });
            """)
            browser.display = Self.turned
            #expect(js.evaluate("seen.join()") == "true,true,portrait-primary,90,inner,portrait-primary")
            browser.display.size = Size(width: 1080, height: 2000)
            #expect(js.evaluate("seen.length") == 5)
            browser.display = DisplayInfo()
            #expect(js.evaluate(Self.state) == "landscape-primary,0")
        }
    }

    @Test func aHiddenPageHearsOfItLater() async throws {
        try await open { browser, tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var seen = []; screen.orientation.onchange = function () { seen.push(screen.orientation.type); };")
            browser.isWindowVisible = false
            browser.display = Self.turned
            #expect(js.evaluate("seen.length + screen.orientation.type") == "0landscape-primary")
            browser.isWindowVisible = true
            #expect(js.evaluate("seen.join()") == "portrait-primary")
        }
    }

    @Test func aScreenCannotBeLocked() async throws {
        try await open { browser, tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var seen = [String(screen.orientation.unlock())];
                function note(error) { seen.push(error.name); }
                function lock() { ['landscape', 'sideways'].forEach(function (name) { screen.orientation.lock(name).catch(note); }); screen.orientation.lock().catch(note); }
                lock();
            """)
            #expect(js.evaluate("seen.join()") == "undefined,NotSupportedError,TypeError,TypeError")
            browser.isWindowVisible = false
            js.run(script: "test", code: "seen = []; try { screen.orientation.unlock(); } catch (error) { note(error); } screen.orientation.lock('any').catch(note);")
            #expect(js.evaluate("seen.join()") == "InvalidStateError,InvalidStateError")
        }
    }

    private func value(of code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        return withExtendedLifetime(page, { JSRuntime(frame: page.frame).evaluate(code) })
    }

    private func open(_ check: (Browser, BrowserTab) throws -> Void) async throws {
        try await ScriptedSite(files: ["/": "<html><body><iframe></iframe></body></html>"]).open { tab in
            try check(try #require(tab.browser), tab)
        }
    }
}
