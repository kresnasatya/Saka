import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ImageElementTests {
    // HTML §4.8.3
    @Test(arguments: [
        ("var i = new Image(30, 20); [i instanceof HTMLImageElement, i.tagName, i.getAttribute('width'), i.getAttribute('height'), i.width, i.height, i.isConnected].join()", "true,IMG,30,20,30,20,false"),
        ("var i = new Image(); [i.width, i.height, i.naturalWidth, i.naturalHeight, i.complete, i.currentSrc, i.alt, i.loading].join()", "0,0,0,0,true,,,eager"),
        ("var i = new Image(); i.src = red; [i.complete, i.naturalWidth, i.src === red].join()", "false,0,true"),
        ("var i = new Image(); i.src = ''; i.complete", "true"),
        ("var i = new Image(); i.width = 12; i.height = '7'; i.outerHTML", "<img width=\"12\" height=\"7\">"),
        ("var i = new Image(); i.loading = 'LAZY'; i.alt = 'cat'; [i.loading, i.alt, i.getAttribute('alt')].join()", "lazy,cat,cat"),
        ("var i = new Image(); i.loading = 'x'; i.loading", "eager"),
        ("try { Image(); 'none' } catch (e) { e.name }", "TypeError"),
        ("Image.prototype === HTMLImageElement.prototype", "true"),
        ("try { HTMLImageElement.prototype.complete; 'none' } catch (e) { e.name }", "TypeError"),
        ("var i = document.getElementById('shown'); [i.width, i.height, i.naturalWidth, i.naturalHeight, i.complete, i.currentSrc === i.src].join()", "80,40,40,20,true,true"),
        ("var i = document.getElementById('hidden'); [i.width, i.height, i.naturalWidth].join()", "9,20,40"),
    ])
    func anImageKnowsItself(code: String, expected: String) async throws {
        try await ImagePage.open(
            "<img id=shown style=\"width: 80px; height: 40px; padding: 5px; border: 1px solid\" src=\"\(ImagePage.wide)\"><img id=hidden width=9 style=\"display: none\" src=\"\(ImagePage.wide)\">",
            { (page: ImagePage) -> Void in
                #expect(await page.reaches("true", "document.getElementById('shown').width > 0"))
                #expect(page.value(code) == expected)
            }
        )
    }

    // HTML §4.8.3 "decode()"
    @Test(arguments: [
        ("var i = new Image(); i.src = wide; watch(i.decode(), i);", "ok:40"), ("var i = new Image(); i.src = broken; watch(i.decode(), i);", "EncodingError"),
        ("var i = new Image(); watch(i.decode(), i);", "EncodingError"), ("var i = new Image(); i.src = red; i.onload = function () { watch(i.decode(), i); };", "ok:1"),
        ("var i = new Image(); i.src = broken; i.onerror = function () { watch(i.decode(), i); };", "EncodingError"),
    ])
    func decodingIsAwaited(code: String, expected: String) async throws {
        try await ImagePage.open("", { (page: ImagePage) -> Void in
            _ = page.value("function watch(promise, i) { promise.then(function () { log.push('ok:' + i.naturalWidth); }, function (e) { log.push(e.name); }); } \(code)")
            #expect(await page.reaches(expected))
        })
    }
}
