@testable import Engine

// MARK: - ObservedPage

@MainActor
struct ObservedPage {
    static let style: String = "<style>html, body, div, p { display: block; margin: 0; } p { padding: 0; }</style>"

    let tab: BrowserTab

    static func open(_ body: String, files: [String: String] = [:], _ check: (ObservedPage) async throws -> Void) async throws {
        let html: String = "<html><head>\(style)</head><body>\(body)</body></html>"
        try await ScriptedSite(files: ["/": html].merging(files, uniquingKeysWith: { _, new in new })).open { tab in
            let page: ObservedPage = ObservedPage(tab: tab)
            page.run(IframePage.errorName + "var log = []; function id(name) { return document.getElementById(name); }")
            await page.draw()
            try await check(page)
        }
    }

    func run(_ code: String) {
        tab.rootFrame.js.run(script: "test", code: code)
    }

    func value(_ code: String) -> String? {
        tab.rootFrame.js.engine.setGlobal("__code", .string(code))
        return tab.rootFrame.js.evaluate("String((0, eval)(__code))")
    }

    // A few frames, with time for the layout in the background and for what scripts wait for.
    func draw() async {
        for _ in 0..<8 {
            tab.browser?.advanceFrame()
            try? await Task.sleep(nanoseconds: 4_000_000)
        }
    }

    func log(after code: String) async -> String? {
        run("log = []; " + code)
        await draw()
        return value("log.join(' ')")
    }
}
