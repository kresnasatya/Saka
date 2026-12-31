import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct QuerySnapshotTests {
    private let page: LayoutTestPage = LayoutTestPage(
        html: "<html><body><div id=box><i id=a class=k>1</i><b id=b>2</b></div><input id=field required></body></html>",
        rules: "div { display: block; } .on + b { background-color: red; }"
    )

    init() {
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
    }

    private func value(_ code: String) -> String? {
        return page.frame.js.evaluate("String(\(code))")
    }

    @Test func queriesShareOneSnapshot() {
        profiler.reset()
        #expect(value("[document.querySelectorAll('i').length, document.querySelectorAll('.k').length, document.querySelector('b').id].join()") == "1,1,b")
        page.frame.dom.setAttribute("class", "k", of: page.firstElement(id: "b")!.ref.id)
        #expect(value("document.querySelectorAll('.k').length") == "2")
        #expect(profiler.snapshot()["style.snapshot.query.build"]?.count == 1)
        #expect(profiler.snapshot()["style.snapshot.query.update"]?.count == 1)
    }

    @Test func aQuerySeesTheChangesBeforeIt() {
        #expect(value("""
            (function () {
                var found = [], box = document.getElementById('box');
                function look(selector) { found.push(document.querySelectorAll(selector).length); }
                look('em'); box.appendChild(document.createElement('em')); look('em');
                look('.x'); box.className = 'x'; look('.x');
                look('div > b'); box.removeChild(document.getElementById('b')); look('div > b');
                return found.join();
            })()
            """) == "0,1,0,1,1,0")
    }

    // Selectors 4 §4.5
    @Test func aSelectorForContentsDoesNotSpoilTheNextQuery() {
        #expect(value("[document.querySelectorAll('div:has(b)').length, document.querySelectorAll('div:has(em)').length, document.querySelectorAll('input:invalid').length, document.querySelectorAll('div').length].join()") == "1,0,1,1")
        #expect(value("[document.querySelectorAll('body:has(i)').length, document.querySelector('#box').querySelectorAll('i:has(+ b)').length].join()") == "1,1")
    }

    @Test func aQueryDoesNotHideAChangeFromTheNextRestyle() throws {
        #expect(value("(document.getElementById('a').className = 'on', document.querySelectorAll('.on + b').length)") == "1")
        page.frame.setNeedsRender()
        page.frame.render()
        #expect(try #require(page.firstElement(id: "b")).style.computed.visual.background.color == BrowserColor(cssName: "red"))
    }

    @Test func aLooseTreeCanBeSearchedAfterThePage() {
        #expect(value("""
            (function () {
                document.querySelector('i');
                var loose = document.createDocumentFragment(), child = document.createElement('em');
                child.innerHTML = '<u class="deep">x</u>';
                loose.appendChild(child);
                return [loose.querySelectorAll('em > .deep').length, document.querySelectorAll('.deep').length].join();
            })()
            """) == "1,0")
    }

    @Test func freedNodesAreGoneFromTheNextQuery() throws {
        #expect(value("document.querySelectorAll('b').length") == "1")
        let gone: ElementRef = try #require(page.firstElement(id: "b"))
        page.frame.js.run(script: "test", code: "document.getElementById('b').remove()")
        page.frame.setNeedsRender()
        page.frame.render()
        page.frame.releaseRemovedNodes(keeping: [])
        #expect(!page.frame.dom.contains(gone.ref.id))
        profiler.reset()
        #expect(value("document.querySelectorAll('b').length") == "0")
        #expect(profiler.snapshot()["style.snapshot.query.build"]?.count == 1)
    }

    @Test func anotherDocumentGetsItsOwnSnapshot() {
        #expect(value("document.querySelectorAll('i').length") == "1")
        page.frame.replaceDOM(HTMLParser(body: "<html><body><i>1</i><i>2</i></body></html>").parse())
        #expect(value("document.querySelectorAll('i').length") == "2")
    }
}
