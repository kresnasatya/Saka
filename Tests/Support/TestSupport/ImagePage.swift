@testable import Engine

// Opens a page with helpers for images, and waits for the value of an expression.
@MainActor
struct ImagePage {
    nonisolated static let red: String = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC"
    nonisolated static let wide: String = "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' width='40' height='20'><path d='M0 0h40v20H0z'/></svg>"

    let tab: BrowserTab

    static func open(_ body: String, headers: [String: String] = [:], _ work: (ImagePage) async throws -> Void) async throws {
        let html: String = """
            <html><body><script>
            var log = [], red = "\(red)", wide = "\(wide)", broken = "data:image/png,x";
            function note(image, name) {
              image.addEventListener('load', function () { log.push(name + ':load:' + image.naturalWidth); });
              image.addEventListener('error', function () { log.push(name + ':error'); });
              return image;
            }
            </script>\(body)</body></html>
            """
        try await ScriptedSite(files: ["/": html], pageHeaders: headers).open({ (tab: BrowserTab) -> Void in try await work(ImagePage(tab: tab)) })
    }

    func value(_ code: String) -> String? {
        tab.rootFrame.js.engine.setGlobal("__code", .string(code))
        return tab.rootFrame.js.evaluate("String((0, eval)(__code))")
    }

    func reaches(_ expected: String, _ code: String = "log.join()") async -> Bool {
        return await ScriptedSite.wait({
            tab.browser?.advanceFrame()
            return value(code) == expected
        })
    }

    func settle() async {
        _ = await ScriptedSite.wait({ !tab.isLoading })
        try? await Task.sleep(nanoseconds: 50_000_000)
    }

    func shownImage(_ id: String) -> (any BrowserImage)? {
        return treeToList(tab.rootFrame.nodes).compactMap({ $0.element }).first(where: { $0.attributes["id"] == id })?.image
    }
}
