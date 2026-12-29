// MARK: - FieldPattern

// HTML §4.10.5.3.6 "compiled pattern regular expression": the patterns run apart from the scripts of the page.
@MainActor
enum FieldPattern {
    private static let engine: any ScriptEngine = makeEngine()

    static func matches(_ pattern: String, _ text: String) -> Bool {
        return (try? engine.call("matches", [pattern.scriptValue, text.scriptValue])) ?? true
    }

    private static func makeEngine() -> any ScriptEngine {
        let engine: any ScriptEngine = PlatformServices.backend.makeScriptEngine()
        do {
            try engine.openScope(ScriptScope(source: source))
        } catch {
            fatalError("the pattern script failed to evaluate: \(error)")
        }
        return engine
    }

    private static let source: String = """
        return {
          matches: function (pattern, text) {
            try { new RegExp(pattern, "v"); } catch (error) { return true; }
            return new RegExp("^(?:" + pattern + ")$", "v").test(text);
          },
        };
        """
}
