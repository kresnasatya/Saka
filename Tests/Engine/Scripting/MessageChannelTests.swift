import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct MessageChannelTests {
    private static let make: String = "var log = [], c = new MessageChannel(), one = c.port1, two = c.port2;"

    // MARK: - One page

    @Test func aMessageGoesToTheOtherPortInALaterTask() async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + """
                var last;
                two.onmessage = function (event) { last = event; log.push(event.data.n); };
                one.postMessage({ n: 1 }); one.postMessage({ n: 2 }); log.push('sent');
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("log.length === 3") == true }))
            #expect(js.evaluate("""
                [log, last.isTrusted, last.origin === '', last.source === null, last.ports.length, last.target === two, c.port1 === one,
                 one instanceof MessagePort, one instanceof EventTarget].join()
            """) == "sent,1,2,true,true,true,0,true,true,true,true")
        }
    }

    @Test func messagesWaitUntilThePortIsStarted() async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + "two.addEventListener('message', function (event) { log.push(event.data); }); one.postMessage('early')")
            js.run(script: "test", code: "var later = false; setTimeout(function () { later = true; }, 20)")
            #expect(await ScriptedSite.wait({ js.evaluate("later") == true }))
            #expect(js.evaluate("log.length") == 0)
            js.run(script: "test", code: "two.start(); two.start(); one.postMessage('late')")
            #expect(await ScriptedSite.wait({ js.evaluate("log.length === 2") == true }))
            #expect(js.evaluate("log.join()") == "early,late")
        }
    }

    @Test(arguments: ["one", "two"])
    func aClosedPortSendsAndReceivesNothing(port: String) async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + """
                two.onmessage = function (event) { log.push(event.data); };
                \(port).close(); one.postMessage('lost');
                var other = new MessageChannel(); other.port2.onmessage = function () { log.push('end'); }; other.port1.postMessage(1);
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("log.length > 0") == true }))
            #expect(js.evaluate("log.join()") == "end")
        }
    }

    // MARK: - Handing a port over

    @Test func aPortCanTravelThroughAnotherPortWithWhatIsWaiting() async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + """
                var inner = new MessageChannel();
                inner.port1.postMessage('waiting');
                two.onmessage = function (event) {
                    log.push(event.ports[0] === event.data.port, event.data.port !== inner.port2, Object.isFrozen(event.ports));
                    event.data.port.onmessage = function (event) { log.push(event.data); };
                };
                one.postMessage({ port: inner.port2 }, [inner.port2]);
                inner.port1.postMessage('later');
                inner.port2.postMessage('from the old object');
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("log.length >= 5") == true }))
            #expect(js.evaluate("log.join()") == "true,true,true,waiting,later")
        }
    }

    @Test(arguments: IframePage.Child.allCases)
    func aPortConnectsTwoFrames(child: IframePage.Child) async throws {
        try await IframePage.open(child) { page in
            page.inner.run(script: "test", code: "onmessage = function (event) { event.ports[0].onmessage = function (e) { this.postMessage(e.data * 2); }; }")
            page.outer.run(script: "test", code: Self.make + "one.onmessage = function (e) { log.push(e.data); }; w.postMessage('port', '*', [two]); one.postMessage(21);")
            #expect(await ScriptedSite.wait({ page.outer.evaluate("log.length === 1") == true }))
            #expect(page.outer.evaluate("log[0]") == 42)
        }
    }

    @Test func aPortOfARemovedFrameIsForgotten() async throws {
        try await IframePage.open(.sameOrigin) { page in
            let inner: JSRuntime = page.inner
            page.inner.run(script: "test", code: "onmessage = function (event) { event.ports[0].start(); parent.ready = true; }; var own = new MessageChannel();")
            page.outer.run(script: "test", code: Self.make + "w.postMessage('port', '*', [two])")
            #expect(await ScriptedSite.wait({ page.outer.evaluate("window.ready === true") == true }))
            #expect(page.tab.messagePorts.ports(of: inner).count == 3)
            page.outer.run(script: "test", code: "f.remove(); one.postMessage('nobody')")
            #expect(page.tab.messagePorts.ports(of: inner).isEmpty)
            #expect(page.tab.messagePorts.ports(of: page.outer).count == 1)
            page.outer.run(script: "test", code: "one.close()")
            #expect(page.tab.messagePorts.ports(of: page.outer).isEmpty)
        }
    }

    @Test func aPortInAMessageNobodyMayReadIsClosed() async throws {
        try await IframePage.open(.otherOrigin) { page in
            page.outer.run(script: "test", code: Self.make + """
                w.postMessage('x', 'https://wrong.example', [two]);
                onmessage = function () { log.push('after'); }; postMessage(1);
            """)
            #expect(await ScriptedSite.wait({ page.outer.evaluate("log.length === 1") == true }))
            #expect(page.tab.messagePorts.ports(of: page.outer).count == 1)
            #expect(page.tab.messagePorts.ports(of: page.inner).isEmpty)
        }
    }

    // MARK: - Tabs

    @Test func portsOfOneTabCannotBeFoundFromAnotherTab() async throws {
        let site: ScriptedSite = ScriptedSite(files: ["/": IframePage.inner])
        try await site.open { (first: BrowserTab) in
            let second: BrowserTab = try await site.openAnotherTab(of: first)
            first.rootFrame.js.run(script: "test", code: Self.make)
            second.rootFrame.js.run(script: "test", code: Self.make + "one.close()")
            #expect(first.messagePorts !== second.messagePorts)
            #expect(first.messagePorts.ports(of: first.rootFrame.js).count == 2)
            #expect(second.messagePorts.ports(of: first.rootFrame.js).isEmpty)
            #expect(second.messagePorts.ports(of: second.rootFrame.js).count == 1)
        }
    }

    @Test func closingATabClosesItsPorts() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { (tab: BrowserTab) in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: Self.make)
            #expect(tab.messagePorts.ports(of: js).count == 2)
            try #require(tab.browser).closeTab(tab)
            #expect(tab.messagePorts.ports(of: js).isEmpty)
        }
    }

    // MARK: - What is refused

    @Test(arguments: [
        ("new MessagePort()", "TypeError"), ("MessageChannel()", "TypeError"), ("one.postMessage()", "TypeError"),
        ("one.postMessage(function () {})", "DataCloneError"), ("one.postMessage(two)", "DataCloneError"), ("one.postMessage(1, [one])", "DataCloneError"),
        ("one.postMessage(1, [two, two])", "DataCloneError"), ("var x = new MessageChannel().port1; one.postMessage(1, [x]); one.postMessage(1, [x])", "DataCloneError"),
        ("one.postMessage(1, { transfer: [document.body] })", "DataCloneError"), ("one.postMessage(1, undefined)", "none"), ("one.postMessage(1, [two])", "none"),
        ("structuredClone(one)", "DataCloneError"), ("MessagePort.prototype.start.call({})", "TypeError"),
    ])
    func misuseIsRefused(code: String, expected: String) async throws {
        try await open { js in
            #expect(js.evaluate(IframePage.errorName + Self.make + "nameOf(function () { \(code); })") == expected)
        }
    }

    @Test func aRefusedMessageLeavesItsPortsAlone() async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + """
                two.onmessage = function (event) { log.push(event.data); };
                try { postMessage(function () {}, '*', [two]); } catch (error) { log.push(error.name); }
                one.postMessage('still works');
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("log.length === 2") == true }))
            #expect(js.evaluate("log.join()") == "DataCloneError,still works")
        }
    }

    @Test func aPageCannotUseThePortsOfAnother() async throws {
        try await IframePage.open(.otherOrigin) { page in
            page.outer.run(script: "test", code: Self.make + "two.onmessage = function (event) { log.push(event.data); }")
            MessagePortBridge(owner: { page.inner }).register(on: page.inner.engine)
            WindowBridge(frame: { page.child }, element: { _ in nil }).register(on: page.inner.engine)
            page.inner.run(script: "test", code: """
                onmessage = function (event) { window.stolen = event.ports.length; };
                for (var id = 1; id < 2000; id++) { _portPost(id, '["forged",[]]', []); _postMessage(_windowID(), '["x",[]]', '*', [id]); _portStart(id); _closePorts([id]); }
            """)
            page.outer.run(script: "test", code: "one.postMessage('real')")
            #expect(await ScriptedSite.wait({ page.outer.evaluate("log.length > 0") == true }))
            #expect(page.outer.evaluate("log.join()") == "real")
            #expect(page.inner.evaluate("window.stolen > 0") != true)
        }
    }

    // MARK: - structuredClone

    @Test func structuredCloneHandsAPortOver() async throws {
        try await open { js in
            js.run(script: "test", code: Self.make + """
                var moved = structuredClone({ port: two }, { transfer: [two] }).port;
                moved.onmessage = function (event) { log.push(event.data, moved !== two); };
                one.postMessage('x');
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("log.length === 2") == true }))
            #expect(js.evaluate("log.join()") == "x,true")
        }
    }

    private func open(_ check: (JSRuntime) async throws -> Void) async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in try await check(tab.rootFrame.js) }
    }
}
