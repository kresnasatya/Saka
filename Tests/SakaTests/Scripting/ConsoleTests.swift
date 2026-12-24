import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct ConsoleTests {
    @Test(arguments: [
        ("console.log('a', 1, null, undefined)", "a 1 null undefined"),
        ("console.warn('Unable to set theme', new Error('no'))", "[warn] Unable to set theme Error: no"),
        ("console.error('bad', 2)", "[error] bad 2"),
        ("console.log(); console.warn(); console.error()", ""),
        ("var warn = console.warn; warn('detached')", "[warn] detached"),
    ])
    func printsEveryArgument(code: String, expected: String) {
        #expect(printed(code) == expected)
    }

    @Test func aValueWithoutTextDoesNotStopThePage() {
        #expect(printed("""
            console.error(Object.create(null), Symbol('s'), { toString: function () { throw new Error('no'); } });
            console.log('after');
        """) == "[error] [object Object] Symbol(s) [object Object]/after")
    }

    private func printed(_ code: String) -> String? {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        js.run(script: "capture", code: "var lines = []; _log = function (line) { lines.push(line); };")
        js.run(script: "console", code: code)
        return js.evaluate("lines.join('/')")
    }
}
