@testable import Engine

// Runs code with a canvas `c`, its context `x`, and helpers to read its pixels.
@MainActor
enum CanvasPage {
    private static let setup: String = """
        var c = document.getElementById('c'), x = c.getContext('2d');
        function pixel(left, top) { return Array.from(x.getImageData(left, top, 1, 1).data).join(); }
        function isRed(left, top) { return pixel(left, top) === '255,0,0,255'; }
        function isClear(left, top) { return pixel(left, top) === '0,0,0,0'; }
        function near(a, b) { return Math.abs(a - b) < 0.001; }
        function caught(work) { try { work(); return 'none'; } catch (error) { return error.name; } }
        x.fillStyle = x.strokeStyle = 'red';
        """

    static func value(_ code: String, prepare: (LayoutTestPage) -> Void = { _ in }) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<canvas id=\"c\" width=\"40\" height=\"40\"></canvas><canvas id=\"plain\" width=\"3\" height=\"2\"></canvas><img id=\"i\">", rules: "")
        prepare(page)
        return withExtendedLifetime(page, {
            page.frame.setURL(WebURL("https://a.example/"))
            page.frame.setJSRuntime(JSRuntime(frame: page.frame))
            page.frame.js.run(script: "setup", code: setup)
            page.frame.js.engine.setGlobal("__code", .string(code))
            return page.frame.js.evaluate("String((0, eval)(__code))")
        })
    }
}
