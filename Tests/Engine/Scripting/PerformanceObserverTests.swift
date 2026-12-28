import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct PerformanceObserverTests {
    // MARK: - observe()

    @Test(arguments: [
        ("o.observe()", "TypeError"), ("o.observe({})", "TypeError"), ("o.observe({ buffered: true })", "TypeError"), ("o.observe(1)", "TypeError"),
        ("o.observe({ entryTypes: ['mark'], type: 'mark' })", "TypeError"), ("o.observe({ entryTypes: ['mark'], buffered: false })", "TypeError"),
        ("o.observe({ entryTypes: 'mark' })", "TypeError"), ("o.observe({ entryTypes: 5 })", "TypeError"),
        ("o.observe({ entryTypes: ['mark'] }); o.observe({ type: 'mark' })", "InvalidModificationError"),
        ("o.observe({ type: 'mark' }); o.observe({ entryTypes: ['mark'] })", "InvalidModificationError"),
        ("o.observe({ type: 'mark' }); o.disconnect(); o.observe({ entryTypes: ['mark'] })", "InvalidModificationError"),
        ("o.observe({ type: 'x' })", "none"), ("o.observe({ entryTypes: ['x'] })", "none"), ("o.observe({ entryTypes: [] })", "none"),
        ("new PerformanceObserver()", "TypeError"), ("new PerformanceObserver({})", "TypeError"), ("PerformanceObserver(function () {})", "TypeError"),
        ("new PerformanceObserverEntryList()", "TypeError"), ("PerformanceObserver.prototype.observe.call({}, { type: 'mark' })", "TypeError"),
        ("PerformanceObserverEntryList.prototype.getEntries.call({})", "TypeError"),
    ])
    func observeChecksItsOptions(code: String, expected: String) {
        let js: JSRuntime = JSRuntime(frame: LayoutTestPage(html: "<p>x</p>", rules: "").frame)
        #expect(js.evaluate("var o = new PerformanceObserver(function () {}), name = 'none'; try { \(code); } catch (error) { name = error.name; } name") == expected)
    }

    @Test(arguments: [
        ("o.observe({ entryTypes: ['mark'] }); o.observe({ entryTypes: ['measure', 'x'] });", "measure"),
        ("o.observe({ entryTypes: ['mark'] }); o.observe({ entryTypes: ['x'] });", "mark"),
        ("o.observe({ type: 'mark' }); o.observe({ type: 'measure' }); o.observe({ type: 'x' });", "mark,measure"),
        ("o.observe({ type: 'mark' }); o.observe({ type: 'mark' });", "mark"),
        ("o.observe({ entryTypes: new Set(['measure', 'mark', 'mark']) });", "mark,measure"),
        ("o.observe({ type: 'mark' }); o.disconnect(); o.observe({ type: 'measure' });", "measure"),
    ])
    func observeAgainReplacesOrAdds(code: String, expected: String) {
        let js: JSRuntime = JSRuntime(frame: LayoutTestPage(html: "<p>x</p>", rules: "").frame)
        #expect(js.evaluate("""
            var o = new PerformanceObserver(function () {}); \(code)
            performance.mark('a'); performance.measure('b');
            o.takeRecords().map(function (e) { return e.entryType; }).join()
        """) == expected)
    }

    // MARK: - Records

    @Test func takingRecordsEmptiesThem() {
        let js: JSRuntime = JSRuntime(frame: LayoutTestPage(html: "<p>x</p>", rules: "").frame)
        #expect(js.evaluate("""
            var o = new PerformanceObserver(function () {}), seen = [o.takeRecords().length];
            o.observe({ type: 'mark' }); performance.mark('a'); performance.mark('b');
            var records = o.takeRecords();
            seen.push(records.length, records[0] === performance.getEntriesByName('a')[0], o.takeRecords().length);
            performance.mark('c'); o.disconnect(); seen.push(o.takeRecords().length); seen.join()
        """) == "0,2,true,0,0")
    }

    @Test func theSupportedTypesAreOneFrozenList() {
        let js: JSRuntime = JSRuntime(frame: LayoutTestPage(html: "<p>x</p>", rules: "").frame)
        #expect(js.evaluate("""
            var types = PerformanceObserver.supportedEntryTypes;
            [types.join('+'), Object.isFrozen(types), types === PerformanceObserver.supportedEntryTypes].join()
        """) == "mark+measure+navigation+resource,true,true")
    }

    // MARK: - Delivery

    @Test func oneLaterCallBringsAllEntriesInOrder() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var o = new PerformanceObserver(function (list, observer, options) {
                  function names(entries) { return entries.map(function (e) { return e.name; }).join('+'); }
                  log.push(names(list.getEntries()), names(list.getEntriesByType('measure')), names(list.getEntriesByName('b')), names(list.getEntriesByName('b', 'measure')),
                    observer === o && this === o, options.droppedEntriesCount, list instanceof PerformanceObserverEntryList);
                });
                o.observe({ entryTypes: ['mark', 'measure'] });
                performance.mark('b', { startTime: 20 }); performance.mark('a', { startTime: 10 }); performance.measure('m', 'a', 'b');
                log.push('sync');
            """)
            #expect(await settled(js, "sync,a+m+b,m,b,,true,0,true"))
        }
    }

    @Test func bufferedAlsoBringsWhatWasThere() async throws {
        try await open { js in
            js.run(script: "test", code: """
                function tell(name) { return function (list) { log.push(name + list.getEntries().map(function (e) { return e.name; }).join('+')); }; }
                performance.mark('old'); performance.mark('gone'); performance.clearMarks('gone');
                new PerformanceObserver(tell('all ')).observe({ type: 'mark', buffered: true });
                new PerformanceObserver(tell('new ')).observe({ type: 'mark' });
                performance.mark('fresh');
            """)
            #expect(await settled(js, "all old+fresh,new fresh"))
        }
    }

    @Test func nothingArrivesAfterDisconnecting() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var gone = new PerformanceObserver(function () { log.push('gone'); }), late = new PerformanceObserver(function () { log.push('late'); });
                gone.observe({ type: 'mark' });
                new PerformanceObserver(function () { log.push('first'); late.disconnect(); }).observe({ type: 'mark' });
                late.observe({ type: 'mark' });
                performance.mark('a'); gone.disconnect();
            """)
            #expect(await settled(js, "first"))
        }
    }

    @Test func aCallbackCanMarkAgain() async throws {
        try await open { js in
            js.run(script: "test", code: """
                new PerformanceObserver(function (list, observer, options) {
                  log.push(list.getEntries().length + ' ' + options.droppedEntriesCount);
                  if (log.length < 3) { performance.mark('x'); performance.mark('y'); }
                }).observe({ type: 'mark' });
                performance.mark('a');
            """)
            #expect(await settled(js, "1 0,2 undefined,2 undefined"))
        }
    }

    @Test func anErrorDoesNotStopTheOthersAndThePageCannotReplaceTheTask() async throws {
        try await open { js in
            js.run(script: "test", code: """
                setTimeout = function () { log.push('replaced'); };
                new PerformanceObserver(function () { throw new Error('expected by PerformanceObserverTests'); }).observe({ type: 'mark' });
                new PerformanceObserver(function () { log.push('second'); }).observe({ type: 'mark' });
                performance.mark('a');
            """)
            #expect(await settled(js, "second"))
        }
    }

    // MARK: - Files and pages

    @Test func aLoadedFileIsAnnounced() async throws {
        try await open(files: ["/data.js": "1"]) { js in
            js.run(script: "test", code: """
                new PerformanceObserver(function (list) {
                  list.getEntries().forEach(function (e) { log.push(e.entryType, e.initiatorType, e.name === location.origin + '/data.js', e.responseEnd > 0); });
                }).observe({ type: 'resource' });
                var x = new XMLHttpRequest(); x.open('GET', '/data.js'); x.send();
            """)
            #expect(await settled(js, "resource,xmlhttprequest,true,true"))
        }
    }

    @Test func aFullListStillAnnouncesAndCountsWhatIsLost() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var record = { name: 'x', initiatorType: 'img', startTime: 0 };
                function watch(type) {
                  new PerformanceObserver(function (list, observer, options) { log.push(type + list.getEntries().length + ' lost ' + options.droppedEntriesCount); }).observe({ type: type });
                }
                performance.setResourceTimingBufferSize(0); watch('resource'); watch('mark');
                for (var i = 0; i < 3; i++) __resourceBuffer.add(record);
                performance.mark('a');
            """)
            #expect(await settled(js, "resource3 lost 3,mark1 lost 0"))
            #expect(js.evaluate("performance.getEntriesByType('resource').length") == 0)
        }
    }

    @Test func theFilesThatFitLaterAreAnnouncedOnce() async throws {
        try await open { js in
            js.run(script: "test", code: """
                performance.setResourceTimingBufferSize(1);
                performance.onresourcetimingbufferfull = function () { performance.setResourceTimingBufferSize(5); };
                new PerformanceObserver(function (list, observer, options) { log.push(list.getEntries().length + ' lost ' + options.droppedEntriesCount); }).observe({ type: 'resource' });
                for (var i = 0; i < 3; i++) __resourceBuffer.add({ name: 'x', initiatorType: 'img', startTime: 0 });
            """)
            #expect(await settled(js, "3 lost 0"))
            #expect(js.evaluate("performance.getEntriesByType('resource').length") == 3)
        }
    }

    @Test func thePageItselfIsAnnouncedAfterItsLoadEvent() async throws {
        let html: String = """
            <body><script>
              var log = [];
              new PerformanceObserver(function (list) {
                list.getEntries().forEach(function (e) { log.push(e.entryType, e.name === location.href, e.loadEventEnd > 0, e.duration === e.loadEventEnd, document.readyState); });
              }).observe({ type: 'navigation' });
              addEventListener('load', function () { log.push('load'); });
            </script></body>
        """
        try await open(html: html) { js in
            #expect(await settled(js, "load,navigation,true,true,true,complete"))
        }
    }

    // MARK: - Workers

    @Test func workersHaveItToo() async throws {
        try await open { js in
            js.run(script: "test", code: """
                var source = "postMessage(PerformanceObserver.supportedEntryTypes.join('+'));"
                  + "new PerformanceObserver(function (list) { postMessage(list.getEntries().length); }).observe({ entryTypes: ['mark', 'resource'] }); performance.mark('a'); performance.mark('b');";
                var w = new Worker(URL.createObjectURL(new Blob([source]))); w.onmessage = function (e) { log.push(e.data); };
            """)
            #expect(await settled(js, "mark+measure,2"))
        }
    }

    // MARK: - Helpers

    private func open(html: String = IframePage.inner, files: [String: String] = [:], _ check: (JSRuntime) async throws -> Void) async throws {
        try await ScriptedSite(files: files.merging(["/": html], uniquingKeysWith: { old, _ in old })).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: "var log = window.log || [];")
            try await check(js)
        }
    }

    private func settled(_ js: JSRuntime, _ expected: String) async -> Bool {
        let hasArrived: Bool = await ScriptedSite.wait({ js.evaluate("log.length >= \(expected.split(separator: ",", omittingEmptySubsequences: false).count)") == true })
        js.run(script: "test", code: "var isLater = false; __setTimeout(__addTimer(function () { isLater = true; }, []), 20);")
        _ = await ScriptedSite.wait({ js.evaluate("isLater") == true })
        let found: String? = js.evaluate("log.join()")
        #expect(found == expected)
        return hasArrived
    }
}
