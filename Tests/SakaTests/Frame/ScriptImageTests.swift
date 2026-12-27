import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct ScriptImageTests {
    // HTML §4.8.4.3.5 "update the image data"
    @Test(arguments: [
        ("var i = note(new Image(), 'a'); i.src = red;", "a:load:1"),
        ("var i = note(document.createElement('img'), 'a'); document.body.appendChild(i); i.setAttribute('src', wide);", "a:load:40"),
        ("var i = note(new Image(), 'a'); i.src = broken;", "a:error"),
        ("var i = note(new Image(), 'a'); i.src = '';", "a:error"),
        ("var i = note(new Image(), 'a'); i.src = broken; i.src = wide;", "a:load:40"),
        ("var i = note(new Image(), 'a'); i.src = red; i.src = red;", "a:load:1"),
        ("var i = new Image(); i.onload = function () { log.push('on'); }; i.src = red;", "on"),
        ("var d = document.createElement('div'); d.innerHTML = '<img>'; note(d.firstChild, 'a').src = red;", "a:load:1"),
        ("var d = document.createElement('div'); d.innerHTML = '<img src=\"' + red + '\">'; note(d.firstChild, 'a');", "a:load:1"),
        ("document.body.insertAdjacentHTML('beforeend', '<img src=\"' + wide + '\">'); note(document.body.lastChild, 'a');", "a:load:40"),
        ("var i = document.createElement('img'); i.src = red; note(i.cloneNode(), 'a');", "a:load:1"),
        ("var i = note(new Image(), 'a'), u = URL.createObjectURL(new Blob([atob(red.split(',')[1])], { type: 'x' })); i.src = u; URL.revokeObjectURL(u); i.src = red;", "a:load:1"),
    ])
    func anImageOfAScriptIsLoaded(code: String, expected: String) async throws {
        try await ImagePage.open("", { (page: ImagePage) -> Void in
            _ = page.value(code)
            #expect(page.value("log.join()") == "", "events come in a later task")
            #expect(await page.reaches(expected))
            await page.settle()
            #expect(page.value("log.join()") == expected)
        })
    }

    @Test func aBlobAddressIsReadAtOnce() async throws {
        try await ImagePage.open("", { (page: ImagePage) -> Void in
            _ = page.value("var b = Uint8Array.from(atob(red.split(',')[1]), function (c) { return c.charCodeAt(0); }), u = URL.createObjectURL(new Blob([b])), i = note(new Image(), 'a'); i.src = u; URL.revokeObjectURL(u);")
            #expect(await page.reaches("a:load:1"))
        })
    }

    @Test func theImageOfThePageHearsAboutItToo() async throws {
        try await ImagePage.open(
            "<img id=i src=\"\(ImagePage.red)\"><img id=x src=\"data:image/png,x\"><img id=e src=''><img id=n><script>['i','x','e','n'].forEach(function (id) { note(document.getElementById(id), id); }); addEventListener('load', function () { log.push('page'); });</script>",
            { (page: ImagePage) -> Void in
                #expect(await page.reaches("e:error,i:load:1,page,x:error", "log.slice().sort().join()"))
                #expect(page.value("log[log.length - 1]") == "page")
            }
        )
    }

    @Test func theOldImageStaysUntilTheNewOneIsThere() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .silence)
        defer { server.stop() }
        let address: String = try await server.start()
        try await ImagePage.open("<img id=i src=\"\(ImagePage.wide)\">", { (page: ImagePage) -> Void in
            _ = page.value("var i = document.getElementById('i'); note(i, 'a'); i.src = '\(address)';")
            #expect(await ScriptedSite.wait({ !server.requests.isEmpty }))
            #expect(page.value("[i.complete, i.naturalWidth, i.currentSrc.slice(0, 9)].join()") == "false,40,data:imag")
            _ = page.value("i.src = red;")
            #expect(await page.reaches("a:load:1"))
            #expect(page.shownImage("i")?.width == 1)
            server.stop()
        })
    }

    @Test func aRemovedSourceTakesTheImageAway() async throws {
        try await ImagePage.open("<img id=i src=\"\(ImagePage.wide)\">", { (page: ImagePage) -> Void in
            _ = page.value("var i = note(document.getElementById('i'), 'a'); i.src = red; i.removeAttribute('src');")
            await page.settle()
            #expect(page.value("log.join()") == "")
            #expect(page.shownImage("i") == nil)
        })
    }

    // HTML §2.5.7
    @Test func aLazyImageWaitsUntilItIsNear() async throws {
        try await ImagePage.open("<div id=far style=\"height: 9000px\"></div>", { (page: ImagePage) -> Void in
            _ = page.value("var i = note(new Image(), 'far'); i.loading = 'lazy'; i.src = red; document.body.appendChild(i); var j = note(new Image(), 'near'); j.src = red; j.loading = 'lazy'; document.body.insertBefore(j, document.body.firstChild);")
            #expect(await page.reaches("near:load:1"))
            await page.settle()
            #expect(page.value("log.join() + i.complete") == "near:load:1false")
            _ = page.value("i.loading = 'eager'")
            #expect(await page.reaches("near:load:1,far:load:1"))
        })
    }

    @Test func thePolicyOfThePageDecides() async throws {
        try await ImagePage.open("", headers: ["content-security-policy": "img-src 'self'"], { (page: ImagePage) -> Void in
            _ = page.value("note(new Image(), 'a').src = red;")
            #expect(await page.reaches("a:error"))
        })
    }

    // HTML §4.8.4.3.5: nothing is fetched for a document that is not shown.
    @Test func anImageOfAnotherDocumentWaitsForThePage() async throws {
        try await ImagePage.open("", { (page: ImagePage) -> Void in
            _ = page.value("var d = new DOMParser().parseFromString('<img src=\"' + red + '\">', 'text/html'), i = note(d.querySelector('img'), 'a');")
            await page.settle()
            #expect(page.value("log.join()") == "")
            _ = page.value("document.body.appendChild(i);")
            #expect(await page.reaches("a:load:1"))
        })
    }

    @Test func anImageNobodyHoldsStillReports() async throws {
        let server: LocalPageServer = try LocalPageServer(reply: .bytes(try #require(Data(base64Encoded: String(ImagePage.red.dropFirst(22)))), type: "image/png"))
        defer { server.stop() }
        let address: String = try await server.start()
        try await ImagePage.open("", { (page: ImagePage) -> Void in
            _ = page.value("(function () { for (var n = 0; n < 5; n++) note(new Image(), 'a').src = '\(address)?' + n; })(); for (var j = 0, junk = []; j < 30000; j++) junk.push({ j: j }); junk = null;")
            page.tab.rootFrame.js.sweepNodes()
            _ = page.value("for (var j = 0, junk = []; j < 30000; j++) junk.push({ j: j }); junk = null;")
            #expect(await page.reaches("5", "log.length"))
        })
    }

    @Test func theAnswerForAnOldPageIsDropped() async throws {
        try await ImagePage.open("", { (page: ImagePage) -> Void in
            _ = page.value("note(new Image(), 'a').src = red;")
            page.tab.rootFrame.setJSRuntime(JSRuntime(frame: page.tab.rootFrame))
            await page.settle()
            #expect(page.value("typeof log") == "undefined")
        })
    }
}
