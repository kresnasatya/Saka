import Foundation

// MARK: - MediaQueryBridge

struct MediaQueryBridge {
    let frame: @MainActor () -> Frame?

    func register(on engine: any ScriptEngine) {
        engine.define("_mediaMatches", {
            [frame] (query: String) -> Bool in
            MainActor.assumeIsolated({ frame()?.matchesMedia(MediaQuery.parse(query)) ?? false })
        })

        engine.define("_mediaText", { (query: String) -> String in MediaQueryParser.text(of: query) })

        engine.define("_watchMedia", {
            [frame] () -> Void in
            MainActor.assumeIsolated({ frame()?.watchMedia() })
        })
    }
}
