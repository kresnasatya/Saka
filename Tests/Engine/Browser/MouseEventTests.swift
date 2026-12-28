import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct MouseEventTests {
    private static let style: String = "<style>body { margin: 0 } #a { width: 100px; height: 40px; border: 5px solid red } #b { width: 100px; height: 40px }</style>"
    private static let watch: String = """
        var log = [], seen = {}; function note(event) { log.push(event.type + ':' + (event.target.id || event.target.nodeName || 'window')); seen[event.type] = event; }
        ['pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click', 'dblclick', 'pointermove', 'mousemove', 'pointerover', 'mouseover', 'pointerout', 'mouseout'].forEach(function (type) { document.addEventListener(type, note); });
        """

    // MARK: - Clicks

    @Test func aClickIsAPressAndARelease() async throws {
        try await Self.open("<div id=a></div>") { tab in
            tab.click(x: 30, y: 20)
            #expect(Self.text("log.filter(function (x) { return !/over|move/.test(x); }).join()", tab) == "pointerdown:a,mousedown:a,pointerup:a,mouseup:a,click:a")
            #expect(Self.text("var c = seen.click; [c instanceof PointerEvent, c instanceof MouseEvent, c instanceof UIEvent, c.isTrusted, c.detail, c.view === window, c.button, c.buttons, c.pointerId, c.pointerType, c.srcElement.id].join()", tab)
                == "true,true,true,true,1,true,0,0,1,mouse,a")
            #expect(Self.text("var d = seen.pointerdown; [d.buttons, d.pressure, d.isPrimary, seen.mousedown.buttons, seen.pointerup.buttons, seen.pointerup.pressure, seen.mousedown instanceof PointerEvent].join()", tab) == "1,0.5,true,1,0,0,false")
        }
    }

    @Test func anEventSaysWhereTheMouseIs() async throws {
        try await Self.open("<div id=a></div><div style='height: 3000px'></div>") { tab in
            let input: MouseInput = MouseInput(position: Point(x: 30, y: 20), screen: Point(x: 530, y: 220), modifiers: [.shift, .command], clickCount: 2)
            tab.press(input)
            tab.release(input)
            #expect(Self.text("var c = seen.click, r = document.getElementById('a').getBoundingClientRect(); [c.clientX, c.clientY, c.x, c.y, c.pageX, c.pageY, c.screenX, c.screenY, c.offsetX - (30 - r.left - 5), c.offsetY - (20 - r.top - 5)].join()", tab) == "30,20,30,20,30,20,530,220,0,0")
            #expect(Self.text("[c.shiftKey, c.metaKey, c.altKey, c.ctrlKey, c.getModifierState('Shift'), c.getModifierState('Alt'), c.detail, seen.dblclick.type].join()", tab) == "true,true,false,false,true,false,2,dblclick")
        }
    }

    // Pointer Events 4 §3.3.12.2: a click has whole coordinates. Saka gives all mouse events whole ones, and only pointer events keep their fractions.
    @Test func onlyPointerEventsHaveFractions() async throws {
        try await Self.open("<div id=a style='margin-left: 0.25px'></div>") { tab in
            let input: MouseInput = MouseInput(position: Point(x: 30.75, y: 20.5), screen: Point(x: 530.75, y: 220.5), clickCount: 2)
            tab.move(input)
            tab.press(input)
            tab.release(input)
            let names: String = "['clientX', 'clientY', 'x', 'y', 'pageX', 'pageY', 'screenX', 'screenY', 'offsetX', 'offsetY', 'layerX', 'layerY']"
            #expect(Self.text("['click', 'dblclick', 'mousedown', 'mouseup', 'mousemove', 'mouseover'].filter(function (type) { return !\(names).every(function (name) { return Number.isInteger(seen[type][name]); }); }).join()", tab) == "")
            #expect(Self.text("var c = seen.click; [c.clientX, c.clientY, c.pageX, c.screenX, c.screenY].join()", tab) == "30,20,30,530,220")
            #expect(Self.text("['pointerdown', 'pointerup', 'pointermove', 'pointerover'].map(function (type) { return seen[type].clientX + '/' + seen[type].screenY; }).join()", tab) == "30.75/220.5,30.75/220.5,30.75/220.5,30.75/220.5")
        }
    }

    @Test func wholeMovesAddUpToTheWholeWay() async throws {
        try await Self.open("<div id=a></div>") { tab in
            tab.rootFrame.js.run(script: "test", code: "var way = 0; document.addEventListener('mousemove', function (event) { way += event.movementX; });")
            for x: CGFloat in [10, 10.4, 10.8, 11.2, 11.6, 12] {
                tab.move(MouseInput(position: Point(x: x, y: 10), screen: Point(x: x, y: 10)))
                tab.browser?.advanceFrame()
            }
            #expect(Self.text("String(way)", tab) == "2")
        }
    }

    @Test(arguments: [("static", true), ("relative", false), ("absolute", false)])
    func theLayerIsTheNearestPositionedBox(position: String, isPage: Bool) async throws {
        try await Self.open("<div id=p style='position: \(position); width: 200px; height: 60px'><div id=a></div></div>") { tab in
            let left: Double = try #require(tab.rootFrame.js.evaluate("document.getElementById('p').getBoundingClientRect().left"))
            let top: Double = try #require(tab.rootFrame.js.evaluate("document.getElementById('p').getBoundingClientRect().top"))
            tab.click(x: left + 24, y: top + 10)
            let place: String? = Self.text("[seen.click.target.id, seen.click.layerX - \(isPage ? "seen.click.pageX" : "24"), seen.click.layerY - \(isPage ? "seen.click.pageY" : "10")].join()", tab)
            #expect(place == "a,0,0")
        }
    }

    @Test func theZoomOfThePageIsTakenOut() async throws {
        try await Self.open("<div id=a></div>") { tab in
            tab.setZoom(2)
            tab.browser?.advanceFrame()
            tab.click(x: 60, y: 40)
            #expect(Self.text("[seen.click.clientX, seen.click.clientY, seen.click.target.id].join()", tab) == "30,20,a")
            #expect(Self.text("String(devicePixelRatio)", tab) == String(Int((tab.browser?.display.scale ?? 0) * 2)))
        }
    }

    @Test(arguments: [("a", 20.0, 70.0, "none"), ("a", 20.0, 30.0, "a")])
    func aClickNeedsBothHalvesOnTheSameElement(from: String, pressY: Double, releaseY: Double, expected: String) async throws {
        try await Self.open("<div id=a></div><div id=b></div>") { tab in
            tab.rootFrame.js.run(script: "test", code: "var on = 'none'; ['a', 'b'].forEach(function (id) { document.getElementById(id).onclick = function () { on = id; }; });")
            tab.press(MouseInput(position: Point(x: 30, y: pressY)))
            tab.release(MouseInput(position: Point(x: 30, y: releaseY)))
            #expect(Self.text("on", tab) == expected)
        }
    }

    @Test func aReleaseWithoutAPressIsNoClick() async throws {
        try await Self.open("<div id=a></div>") { tab in
            tab.release(MouseInput(position: Point(x: 30, y: 20)))
            tab.press(MouseInput(position: Point(x: 30, y: 20)))
            tab.release(MouseInput(position: Point(x: -30, y: -20)))
            #expect(Self.text("String(log.filter(function (x) { return /click/.test(x); }).length)", tab) == "0")
        }
    }

    @Test func aStoppedPointerdownSendsNoMouseEvents() async throws {
        try await Self.open("<div id=a></div>") { tab in
            tab.rootFrame.js.run(script: "test", code: "document.addEventListener('pointerdown', function (event) { event.preventDefault(); });")
            tab.click(x: 30, y: 20)
            #expect(Self.text("log.filter(function (x) { return !/over|move/.test(x); }).join()", tab) == "pointerdown:a,pointerup:a,click:a")
        }
    }

    @Test func aPressedElementMayDisappear() async throws {
        try await Self.open("<div id=a></div><div id=b></div>") { tab in
            tab.rootFrame.js.run(script: "test", code: "document.getElementById('a').onmousedown = function () { this.remove(); };")
            tab.click(x: 30, y: 20)
            tab.browser?.advanceFrame()
            tab.move(MouseInput(position: Point(x: 30, y: 20)))
            tab.browser?.advanceFrame()
            #expect(Self.text("log.filter(function (x) { return /click:a/.test(x); }).join()", tab) == "")
            #expect(Self.text("log[log.length - 1]", tab) == "mousemove:b")
        }
    }

    // MARK: - Moving

    @Test func movingSendsOneMoveForEachFrame() async throws {
        try await Self.open("<div id=a></div><div id=b></div>") { tab in
            tab.move(MouseInput(position: Point(x: 10, y: 10)))
            tab.move(MouseInput(position: Point(x: 30, y: 20)))
            tab.browser?.advanceFrame()
            #expect(Self.text("log.join()", tab) == "pointerover:a,mouseover:a,pointermove:a,mousemove:a")
            #expect(Self.text("[seen.mousemove.clientX, seen.pointermove.button, seen.pointermove.isTrusted].join()", tab) == "30,-1,true")
            tab.rootFrame.js.run(script: "test", code: "log = []; var inner = []; ['a', 'b'].forEach(function (id) { ['mouseenter', 'pointerleave'].forEach(function (type) { document.getElementById(id).addEventListener(type, function (event) { inner.push(type + id + event.bubbles); }); }); });")
            tab.move(MouseInput(position: Point(x: 34, y: 70)))
            tab.browser?.advanceFrame()
            #expect(Self.text("log.join()", tab) == "pointerout:a,mouseout:a,pointerover:b,mouseover:b,pointermove:b,mousemove:b")
            #expect(Self.text("[inner.join(), seen.mouseout.relatedTarget.id, seen.mouseover.relatedTarget.id, seen.mousemove.movementX, seen.mousemove.movementY].join()", tab) == "pointerleaveafalse,mouseenterbfalse,b,a,4,50")
        }
    }

    @Test func aMoveKnowsThatTheButtonIsDown() async throws {
        try await Self.open("<div id=a></div>") { tab in
            tab.press(MouseInput(position: Point(x: 10, y: 10)))
            tab.move(MouseInput(position: Point(x: 30, y: 20)))
            tab.browser?.advanceFrame()
            #expect(Self.text("[seen.pointermove.buttons, seen.pointermove.pressure].join()", tab) == "1,0.5")
        }
    }

    // MARK: - Iframes and shadow trees

    @Test func aClickInAnIframeStaysInside() async throws {
        try await IframePage.open(.otherOrigin) { page in
            page.tab.browser?.advanceFrame()
            page.outer.run(script: "test", code: "var clicks = 0; addEventListener('click', function () { clicks++; }, true); var box = f.getBoundingClientRect();")
            page.inner.run(script: "test", code: "var log = []; ['mousedown', 'click'].forEach(function (type) { addEventListener(type, function (event) { log.push(type + event.clientX + '/' + event.clientY + event.isTrusted); }); });")
            let x: Double = try #require(page.outer.evaluate("box.left + f.clientLeft"))
            let y: Double = try #require(page.outer.evaluate("box.top + f.clientTop"))
            page.tab.click(x: x + 20, y: y + 30)
            #expect(page.inner.evaluate("log.join()") == "mousedown20/30true,click20/30true")
            #expect(page.outer.evaluate("clicks") == 0)
        }
    }

    @Test func aClosedShadowTreeStaysHidden() async throws {
        try await Self.open("<div id=a></div><div id=b></div>") { tab in
            tab.rootFrame.js.run(script: "test", code: "var root = document.getElementById('a').attachShadow({ mode: 'closed' }); root.innerHTML = '<p id=one style=\"margin:0;height:15px\"></p><p id=two style=\"margin:0;height:15px\"></p>'; var inside = []; root.addEventListener('mouseover', function (event) { inside.push(event.target.id + (event.relatedTarget && event.relatedTarget.id)); });")
            tab.browser?.advanceFrame()
            for y: CGFloat in [80, 30, 45] {
                tab.move(MouseInput(position: Point(x: 30, y: y)))
                tab.browser?.advanceFrame()
            }
            #expect(Self.text("inside.join()", tab) == "oneb,twoone")
            #expect(Self.text("log.filter(function (x) { return /mouseo/.test(x); }).join()", tab) == "mouseover:b,mouseout:b,mouseover:a")
        }
    }

    // MARK: - What a click does

    @Test(arguments: [
        ("", "true,input:true,change:true"), ("box.onclick = function (event) { log.push('click:' + box.checked); };", "true,click:true,input:true,change:true"),
        ("box.onclick = function (event) { log.push('click:' + box.checked); event.preventDefault(); };", "false,click:true"),
    ])
    func aCheckboxChangesBeforeItsClick(code: String, expected: String) async throws {
        try await Self.open("<input type=checkbox id=box>") { tab in
            tab.rootFrame.js.run(script: "test", code: "log = []; var box = document.getElementById('box'), log = []; ['input', 'change'].forEach(function (type) { document.addEventListener(type, function (event) { log.push(type + ':' + event.target.checked); }); }); \(code)")
            let x: Double = try #require(tab.rootFrame.js.evaluate("box.getBoundingClientRect().left + 4"))
            let y: Double = try #require(tab.rootFrame.js.evaluate("box.getBoundingClientRect().top + 4"))
            tab.click(x: x, y: y)
            #expect(Self.text("[box.checked].concat(log).filter(function (x) { return !/pointer|mouse|:box/.test(x); }).join()", tab) == expected)
        }
    }

    @Test(arguments: ["<label id=text><input type=checkbox id=box> <span id=a>words</span></label>", "<input type=checkbox id=box><label for=box id=a>words</label>"])
    func aLabelClicksItsField(html: String) async throws {
        try await Self.open(html) { tab in
            let x: Double = try #require(tab.rootFrame.js.evaluate("document.getElementById('a').getBoundingClientRect().left + 14"))
            let y: Double = try #require(tab.rootFrame.js.evaluate("document.getElementById('a').getBoundingClientRect().top + 10"))
            tab.click(x: x, y: y)
            #expect(Self.text("[document.getElementById('box').checked, log.filter(function (x) { return /^click:box/.test(x); }).length, seen.click.isTrusted].join()", tab) == "true,1,true")
        }
    }

    @Test(arguments: [
        ("box.click(); [box.checked, seen.click.isTrusted, seen.click.pointerId, seen.click.detail, seen.click.clientX].join()", "true,false,-1,0,0"),
        ("box.disabled = true; box.setAttribute('disabled', ''); box.click(); [box.checked, log.length].join()", "false,0"),
        ("var count = 0; box.onclick = function () { count++; box.click(); }; box.click(); String(count)", "1"),
        ("box.checked = true; [box.checked, box.hasAttribute('checked')].join()", "true,false"),
        ("var loose = document.createElement('input'); loose.type = 'checkbox'; loose.click(); String(loose.checked)", "true"),
    ])
    func aScriptCanClick(code: String, expected: String) async throws {
        try await Self.open("<input type=checkbox id=box>") { tab in
            #expect(Self.text("var box = document.getElementById('box'); \(code)", tab) == expected)
        }
    }

    // MARK: - Making events

    @Test(arguments: [
        ("var e = new MouseEvent('x', { clientX: 3, clientY: 4, button: 2, ctrlKey: true, relatedTarget: document.body, detail: 7 }); [e.x, e.y, e.button, e.ctrlKey, e.relatedTarget === document.body, e.detail, e.isTrusted, e.view, e.bubbles]", "3,4,2,true,true,7,false,,false"),
        ("var e = new PointerEvent('x', { pointerId: 9, pointerType: 'pen', pressure: 0.25, tiltX: 5 }); [e.pointerId, e.pointerType, e.pressure, e.tiltX, e.width, e.height, e.isPrimary, e.twist, e.getCoalescedEvents().length]", "9,pen,0.25,5,1,1,false,0,0"),
        ("var e = new MouseEvent('x'); [e.clientX, e.pageX, e.offsetX, e.screenX, e.button, e.movementX, e.relatedTarget, e.srcElement]", "0,0,0,0,0,0,,"),
        ("var name; try { new UIEvent('x', { view: 3 }); } catch (error) { name = error.name; } [name, String(new PointerEvent('x'))]", "TypeError,[object PointerEvent]"),
    ])
    func scriptsCanMakeMouseEvents(code: String, expected: String) async throws {
        try await Self.open("<div id=a></div>") { tab in
            #expect(tab.rootFrame.js.evaluate("(0, eval)(`\(code)`).join()") == expected)
        }
    }

    // MARK: - Box sizes

    @Test func elementsKnowTheirSize() async throws {
        try await Self.open("<div id=a></div><span id=s>word</span><input id=i><p id=n style='display: none'></p>") { tab in
            #expect(Self.text("var a = document.getElementById('a'); [a.offsetWidth, a.offsetHeight, a.clientWidth, a.clientHeight, a.clientLeft, a.clientTop].join()", tab) == "110,50,100,40,5,5")
            #expect(Self.text("var s = document.getElementById('s'), n = document.getElementById('n'); [s.offsetWidth > 0, s.clientWidth, n.offsetWidth, n.clientHeight, document.createElement('p').offsetWidth, document.getElementById('i').offsetWidth > 0].join()", tab) == "true,0,0,0,0,true")
            #expect(Self.text("[document.documentElement.clientWidth === innerWidth, document.documentElement.clientHeight === innerHeight].join()", tab) == "true,true")
        }
    }

    // MARK: - Helpers

    private static func text(_ code: String, _ tab: BrowserTab) -> String? {
        return tab.rootFrame.js.evaluate("(0, eval)(\(String(reflecting: code)))")
    }

    private static func open(_ html: String, _ check: (BrowserTab) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": "<html><head>\(style)</head><body>\(html)</body></html>"]).open { tab in
            tab.rootFrame.js.run(script: "watch", code: watch)
            tab.browser?.advanceFrame()
            try await check(tab)
        }
    }
}
