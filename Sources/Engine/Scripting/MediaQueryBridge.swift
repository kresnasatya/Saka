import Foundation

// MARK: - MediaQueryBridge

struct MediaQueryBridge {
    let frame: @MainActor () -> Frame?

    func register(on functions: any ScriptFunctions) {
        functions.define("_mediaMatches", {
            [frame] (query: String) -> Bool in
            MainActor.assumeIsolated({ frame()?.matchesMedia(MediaQuery.parse(query)) ?? false })
        })

        functions.define("_mediaText", { (query: String) -> String in MediaQueryParser.text(of: query) })

        functions.define("_watchMedia", {
            [frame] () -> Void in
            MainActor.assumeIsolated({ frame()?.watchMedia() })
        })
    }
}
