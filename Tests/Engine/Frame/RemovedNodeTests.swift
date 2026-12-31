import Foundation
import Testing

@testable import Engine
@testable import TestSupport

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
        for _ in 0..<60 { change(page, Self.replaceList) }

        #expect(page.frame.dom.nodeCount < 1_200)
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
            """)
            collectGarbage(page.frame.js)
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        #expect(page.frame.dom.liveCount < 1_300)
        expectIncrementalMatchesFull(page)
    }

    // HTML §4.12.1 "already started"
    @Test func whatWasKnownOfAFreedScriptDoesNotStickToTheNextOne() async {
        let page: LayoutTestPage = open(#"<div id="list"></div>"#)
        page.frame.setURL(WebURL("https://site.example/"))
        change(page, "var ran = 0;")
        for round in 1...40 {
            change(page, """
                (function () {
                    var list = document.getElementById('list');
                    list.innerHTML = '';
                    for (var i = 0; i < 15; i++) {
                        var script = document.createElement('script');
                        script.textContent = 'ran++';
                        list.appendChild(script);
                        list.appendChild(document.createElement('p')).textContent = 'row';
                    }
                })();
                """)
            collectGarbage(page.frame.js)
            try? await Task.sleep(nanoseconds: 5_000_000)
            #expect(page.frame.js.evaluate("String(ran)") == "\(round * 15)")
        }
        #expect(page.frame.dom.nodeCount < 40 * 45)
        expectIncrementalMatchesFull(page)
    }

    @Test func aShadowTreeInAReusedPlaceHasItsOwnLook() async {
        let page: LayoutTestPage = open(#"<div id="list"></div>"#)
        for round in 0..<40 {
            let isRed: Bool = round % 2 == 0
            let style: String = isRed ? "<style>b { background-color: red }</style>" : ""
            change(page, """
                (function () {
                    var list = document.getElementById('list');
                    list.innerHTML = '';
                    for (var i = 0; i < 12; i++) {
                        var host = list.appendChild(document.createElement('div'));
                        host.attachShadow({ mode: 'open' }).innerHTML = '\(style)<b>shadow</b>';
                    }
                })();
                """)
            collectGarbage(page.frame.js)
            try? await Task.sleep(nanoseconds: 5_000_000)
            let looks: [Bool] = shadowIncludingTree(page.frame.nodes).filter({ $0.element?.tag == "b" })
                .map({ $0.style.computed.visual.background.color == BrowserColor(cssName: "red") })
            #expect(looks.count == 12 && looks.allSatisfy({ $0 == isRed }), "round \(round)")
        }
        #expect(page.frame.dom.nodeCount < 40 * 48)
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

        page.tab.type("a")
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
                frame.js.run(script: "test", code: Self.replaceList)
                collectGarbage(frame.js)
                frame.render()
                frame.js.sweepNodes()
                try? await Task.sleep(nanoseconds: 5_000_000)
            }
            #expect(frame.state.document.resources.images.lazy == [images[1]])
        }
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
