import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct RemovedNodeTests {
    private static let rules: String = """
        html { width: 600px; } body { display: block; } div { display: block; } p { display: block; }
        .hidden { display: none; } p:hover { color: green; }
        """
    private static let replaceList: String = """
        (function () {
            var html = '';
            for (var i = 0; i < 12; i++) html += '<p class="' + (i % 5 ? 'row' : 'hidden') + '">row <b>' + i + '</b><!-- c --></p>';
            document.getElementById('list').innerHTML = html;
        })();
        """

    @Test func aPageThatKeepsReplacingItsContentDoesNotGrow() {
        let page: LayoutTestPage = open(#"<div id="list"></div><p>after</p>"#)
        for _ in 0..<15 { change(page, Self.replaceList) }

        #expect(page.frame.dom.nodeCount > 800)
        #expect(page.frame.dom.liveCount < 400)
        #expect(page.frame.document.map({ $0.inputs.nodes.compactMap({ $0 }).count < 400 }) == true)
        expectIncrementalMatchesFull(page)
    }

    @Test func removedElementsAScriptTouchedAreFreedToo() async {
        let page: LayoutTestPage = open(#"<div id="list"></div>"#)
        for _ in 0..<8 {
            change(page, """
                for (var i = 0; i < 100; i++) {
                    var row = document.createElement('p');
                    document.getElementById('list').appendChild(row).appendChild(document.createElement('b'));
                    row.remove();
                }
                row = null;
                for (var j = 0, junk = []; j < 30000; j++) junk.push({ j: j });
                junk = null;
            """)
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        #expect(page.frame.dom.nodeCount > 1_600)
        #expect(page.frame.dom.liveCount < 1_300)
        expectIncrementalMatchesFull(page)
    }

    @Test func aRemovedTreeAScriptHoldsComesBackWhole() {
        let page: LayoutTestPage = open(#"<div id="keep"><p>one <b id="deep">two</b></p></div><div id="list"></div>"#)
        change(page, "var held = document.getElementById('deep'); held.extra = 'kept'; document.getElementById('keep').remove();")
        for _ in 0..<6 { change(page, Self.replaceList) }
        change(page, "document.body.appendChild(held.parentNode.parentNode)")

        #expect(page.frame.js.evaluate("[document.getElementById('keep').textContent, document.getElementById('deep').extra].join('|')") == "one two|kept")
        expectIncrementalMatchesFull(page)
    }

    @Test func aFocusedHoveredAndSelectedElementCanBeRemoved() throws {
        let page: LayoutTestPage = open(#"<p id="p">say hello world</p><input id="field"><div id="list"></div>"#)
        let point: Point = page.textPoint("hello", offset: 2)
        let zoom: CGFloat = page.tab.pageZoom
        page.tab.hover(x: point.x * zoom, y: point.y * zoom)
        page.tab.pressText(x: point.x * zoom, y: point.y * zoom, clickCount: 2)
        page.frame.focusElement(try #require(page.firstElement(id: "field")))
        change(page, "document.getElementById('p').remove(); document.getElementById('field').remove();")
        for _ in 0..<6 { change(page, Self.replaceList) }

        page.frame.keypress("a")
        _ = page.tab.selectedText
        page.tab.hover(x: 5, y: 5)
        page.frame.blur()
        change(page, Self.replaceList)
        expectIncrementalMatchesFull(page)
    }

    @Test func nothingIsFreedWhileALayoutIsStillDue() {
        let page: LayoutTestPage = open(#"<div id="list"></div>"#)
        for _ in 0..<8 { page.frame.js.run(script: "test", code: Self.replaceList) }
        let before: Int = page.frame.dom.liveCount
        page.frame.js.sweepNodes()
        #expect(page.frame.dom.liveCount == before)

        page.frame.runAnimationFrame()
        #expect(page.frame.dom.liveCount < before)
        expectIncrementalMatchesFull(page)
    }

    @Test func aRemovedLazyImageIsNoLongerWaitedFor() async throws {
        let html: String = """
            <html><body><img id="gone" loading="lazy" src="/a.png"><img loading="lazy" src="/b.png"><div id="list"></div></body></html>
            """
        try await ScriptedSite(files: ["/": html]).open { tab in
            let frame: Frame = tab.rootFrame
            let images: [NodeID] = frame.dom.descendants(of: frame.dom.root, tag: "img")
            frame.state.document.resources.images.lazy = images
            frame.js.run(script: "test", code: "document.getElementsByTagName('img')[0].remove()")
            for _ in 0..<5 {
                frame.js.run(script: "test", code: Self.replaceList + "for (var j = 0, junk = []; j < 30000; j++) junk.push({ j: j }); junk = null;")
                frame.render()
                frame.js.sweepNodes()
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
            #expect(frame.state.document.resources.images.lazy == [images[1]])
        }
    }

    @Test func aPageCannotFreeANodeWhileItsEventRuns() throws {
        let page: LayoutTestPage = open(#"<p id="p">text</p>"#)
        let target: ElementRef = try #require(page.firstElement(id: "p"))
        change(page, """
            document.getElementById('p').addEventListener('click', function (event) {
                event.target.remove();
                __nodes.sweep = function () { return []; };
                __nodes.sweep();
            });
        """)
        _ = page.frame.js.dispatchEvent(type: "click", el: target.ref)
        #expect(page.frame.dom.contains(target.id))
        #expect(target.tag == "p")
    }

    @Test func aPageThatLaysOutInTheBackgroundFreesNodesToo() async throws {
        let html: String = #"<html><head><style>div, p { display: block }</style></head><body><div id="list"></div></body></html>"#
        try await ScriptedSite(files: ["/": html]).open { tab in
            tab.browser?.usesAsyncLayout = true
            for round in 0..<15 {
                tab.rootFrame.js.run(script: "test", code: Self.replaceList)
                tab.rootFrame.runAnimationFrame()
                if round % 3 == 0 { tab.rootFrame.js.sweepNodes() }
                #expect(await ScriptedSite.wait({ !tab.rootFrame.isLayoutInFlight }))
            }
            #expect(tab.rootFrame.dom.nodeCount > 800)
            #expect(tab.rootFrame.dom.liveCount < 400)
            #expect(tab.rootFrame.js.evaluate("document.querySelectorAll('b').length") == 12)
        }
    }

    @Test func aLateImageForAFreedElementIsIgnored() {
        let page: LayoutTestPage = open(#"<div id="list"></div>"#)
        let loose: ElementRef = page.frame.dom.ref(page.frame.dom.createElement(tag: "p", attributes: [:])).element!
        for _ in 0..<8 { change(page, Self.replaceList) }
        #expect(!page.frame.dom.contains(loose.id))
        #expect(loose.ref.element == nil && loose.attributes.isEmpty && loose.children.isEmpty)
    }

    private func change(_ page: LayoutTestPage, _ code: String) {
        page.frame.js.run(script: "test", code: code)
        page.frame.runAnimationFrame()
    }

    private func open(_ html: String) -> LayoutTestPage {
        let page: LayoutTestPage = LayoutTestPage(html: html, rules: Self.rules)
        page.frame.setJSRuntime(JSRuntime(frame: page.frame))
        return page
    }
}
