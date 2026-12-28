import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct WindowClassTests {
    private static let page: LayoutTestPage = LayoutTestPage(html: "<body></body>", rules: "")
    private static let js: JSRuntime = JSRuntime(frame: page.frame)

    @Test(arguments: [
        ("window instanceof Window", "true"), ("Object.prototype.toString.call(window)", "[object Window]"), ("[null, 1, {}, undefined].some(function (value) { return value instanceof Window; })", "false"),
        ("document.body instanceof Window", "false"), ("window.toString()", "[object Window]"), ("'hasOwnProperty' in window && typeof window.addEventListener", "function"),
        ("var name; try { new Window(); } catch (e) { name = e.name; } name", "TypeError"),
    ])
    func aWindowHasItsClass(code: String, expected: String) {
        Self.js.engine.setGlobal("__code", .string(code))
        #expect(Self.js.evaluate("String((0, eval)(__code))") == expected)
    }

    @Test func aWindowOfAnotherOriginIsNotOne() async throws {
        try await IframePage.open(.otherOrigin) { page in
            #expect(page.outer.evaluate("w instanceof Window") == false)
        }
    }

    @Test func theWindowOfAFrameHasTheClassOfItsPage() async throws {
        try await IframePage.open(.sameOrigin) { page in
            #expect(page.outer.evaluate("[w instanceof w.Window, w instanceof Window, window instanceof w.Window].join()") == "true,false,false")
        }
    }
}
