import Testing

@testable import Engine
@testable import TestSupport

// HTML §4.8.8
@Suite(.serialized)
@MainActor
struct VideoElementTests {
    @Test(arguments: [
        ("[v.videoWidth, v.videoHeight].join()", "0,0"), ("v.width = 5; v.setAttribute('width', '5'); v.videoWidth = 7; v.videoWidth", "0"),
        ("['videoWidth' in document.createElement('audio'), 'videoHeight' in document.createElement('audio')].join()", "false,false"),
        ("var thrown = 'none'; try { HTMLVideoElement.prototype.videoWidth; } catch (error) { thrown = error.name; } thrown", "TypeError"),
    ])
    func aVideoThatIsNotLoadedHasNoSize(code: String, expected: String) {
        let page: LayoutTestPage = LayoutTestPage(html: "<p>x</p>", rules: "")
        let js: JSRuntime = JSRuntime(frame: page.frame)
        #expect(js.evaluate("var v = document.createElement('video'); String(eval(`\(code)`))") == expected)
        withExtendedLifetime(page, {})
    }
}
