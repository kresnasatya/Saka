import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct WritableStreamTests {
    private static let helpers: String = """
        var log = [];
        async function nameOf(call) { try { await call(); return 'none'; } catch (error) { return error.name || String(error); } }
        function turn() { return new Promise(function (resolve) { setTimeout(resolve, 5); }); }
        function source(chunks) { return new ReadableStream({ start: function (c) { chunks.forEach(function (x) { c.enqueue(x); }); c.close(); }, cancel: function (why) { log.push('cancel ' + (why.name || why)); } }); }
        function sink(more) {
          return new WritableStream(Object.assign({
            write: function (chunk) { log.push(chunk); }, close: function () { log.push('close'); }, abort: function (why) { log.push('abort ' + (why.name || why)); },
          }, more));
        }

        """

    // MARK: - Writing

    @Test func chunksAreWrittenOneAfterTheOther() async {
        #expect(await result("""
            var running = 0, s = sink({ write: async function (x) { log.push(x + ':' + ++running); await turn(); running--; } }), w = s.getWriter();
            log.push(s.locked, w.desiredSize); w.write('a'); w.write('b'); log.push(w.desiredSize); await w.close(); await w.closed; log.push(w.desiredSize);
            return log.join();
        """) == "true,1,-1,a:1,b:1,close,0")
    }

    @Test func readyWaitsUntilThereIsRoom() async {
        #expect(await result("""
            var free, w = sink({ write: function () { return new Promise(function (resolve) { free = resolve; }); } }).getWriter();
            await w.ready; w.write(1); var isReady = false; w.ready.then(function () { isReady = true; });
            await turn(); log.push(isReady); free(); await turn(); log.push(isReady); return log.join();
        """) == "false,true")
    }

    @Test func aFailedWriteEndsTheStream() async {
        #expect(await result("""
            var w = sink({ write: function () { throw new RangeError('x'); } }).getWriter();
            return [await nameOf(function () { return w.write(1); }), await nameOf(function () { return w.write(2); }), await nameOf(function () { return w.closed; }),
              await nameOf(function () { return w.close(); }), w.desiredSize === null].join();
        """) == "RangeError,RangeError,RangeError,TypeError,true")
    }

    @Test func abortDropsWhatIsWaiting() async {
        #expect(await result("""
            var signal, w = sink({ start: function (c) { signal = c.signal; }, write: function (x) { log.push(x); return turn(); } }).getWriter(); await turn();
            var first = w.write(1), second = nameOf(function () { return w.write(2); }); await w.abort('stop'); await first;
            log.push(await second, signal.aborted, signal.reason); return log.join();
        """) == "1,abort stop,stop,true,stop")
    }

    @Test(arguments: [
        ("new WritableStream({ type: 'x' })", "RangeError"), ("new WritableStream({ write: 1 })", "TypeError"), ("new WritableStream(null)", "TypeError"), ("new WritableStream({}, { highWaterMark: -1 })", "RangeError"),
        ("var s = sink(); s.getWriter(); s.getWriter()", "TypeError"), ("var s = sink(); s.getWriter(); return s.close()", "TypeError"), ("var s = sink(); s.close(); return s.close()", "TypeError"),
        ("new WritableStreamDefaultWriter({})", "TypeError"), ("new WritableStreamDefaultController()", "TypeError"), ("var w = sink().getWriter(); w.releaseLock(); return w.write(1)", "TypeError"),
        ("structuredClone(sink())", "DataCloneError"), ("return source([]).pipeTo({})", "TypeError"), ("return source([]).pipeTo()", "TypeError"), ("return source([]).pipeTo(sink(), { signal: 1 })", "TypeError"),
        ("var s = source([]); s.getReader(); return s.pipeTo(sink())", "TypeError"), ("var s = sink(); s.getWriter(); return source([]).pipeTo(s)", "TypeError"),
        ("source([]).pipeThrough({ readable: source([]) })", "TypeError"), ("source([]).pipeThrough({ writable: sink() })", "TypeError"),
    ])
    func refuses(code: String, expected: String) async {
        #expect(await result("return nameOf(function () { \(code); });") == expected)
    }

    // MARK: - Copying

    @Test func pipeToCopiesEverythingAndCloses() async {
        #expect(await result("""
            var from = source(['a', 'b']), to = sink(), done = from.pipeTo(to); log.push(from.locked, to.locked); await done; log.push(from.locked, to.locked);
            var open = sink(); await source(['c']).pipeTo(open, { preventClose: true }); await open.getWriter().write('d'); return log.join();
        """) == "true,true,a,b,close,false,false,c,d")
    }

    @Test func aSlowSinkSlowsTheSource() async {
        #expect(await result("""
            var made = 0, most = 0, written = 0;
            var from = new ReadableStream({ pull: function (c) { most = Math.max(most, ++made - written); c.enqueue(made); if (made === 20) c.close(); } }, { highWaterMark: 0 });
            await from.pipeTo(new WritableStream({ write: async function () { await Promise.resolve(); written++; } })); return written + ',' + (most <= 3);
        """) == "20,true")
    }

    @Test func errorsGoToTheOtherSide() async {
        #expect(await result("""
            var bad = new ReadableStream({ pull: function (c) { c.error(new RangeError('x')); } }); log.push(await nameOf(function () { return bad.pipeTo(sink()); }));
            log.push(await nameOf(function () { return source([1, 2, 3]).pipeTo(sink({ write: function () { throw new EvalError('x'); } })); }));
            var endless = new ReadableStream({ cancel: function (why) { log.push('cancel ' + why.name); } });
            log.push(await nameOf(function () { return endless.pipeTo(sink({ start: function () { return Promise.reject(new EvalError('x')); } })); })); return log.join('|');
        """) == "abort RangeError|RangeError|cancel EvalError|EvalError|cancel EvalError|EvalError")
    }

    @Test func aSignalStopsACopy() async {
        #expect(await result("""
            var c = new AbortController(), from = new ReadableStream({ cancel: function (why) { log.push('cancel ' + why.name); } }), to = sink();
            var copy = nameOf(function () { return from.pipeTo(to, { signal: c.signal }); }); await turn(); c.abort(); log.push(await copy, from.locked, to.locked);
            log.push(await nameOf(function () { return source([1]).pipeTo(sink(), { signal: AbortSignal.abort('early'), preventAbort: true, preventCancel: true }); })); return log.join();
        """) == "abort AbortError,cancel AbortError,AbortError,false,false,early")
    }

    @Test func pipeThroughGivesTheOtherEnd() async {
        #expect(await result("""
            var out, transform = { readable: new ReadableStream({ start: function (c) { out = c; } }), writable: sink({ write: function (x) { out.enqueue(x * 2); }, close: function () { out.close(); } }) };
            for await (var x of source([1, 2]).pipeThrough(transform)) log.push(x); return log.join();
        """) == "2,4")
    }

    @Test func workersHaveItToo() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var got, w = new Worker(URL.createObjectURL(new Blob(["new Blob(['abc']).stream().pipeTo(new WritableStream({ write: function (c) { postMessage(c.length); } }), { signal: new AbortController().signal });"])));
                w.onmessage = function (event) { got = event.data; };
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("got === 3") == true }))
        }
    }

    // MARK: - Helpers

    private func result(_ code: String) async -> String? {
        var answer: String?
        try? await ScriptedSite(files: ["/": IframePage.inner]).open({ tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: Self.helpers + "var answer; (async function () { \(code)\n})().then(function (x) { answer = String(x); }, function (e) { answer = 'failed: ' + e; });")
            guard await ScriptedSite.wait({ js.evaluate("answer !== undefined") == true }) else { return }
            answer = js.evaluate("answer")
        })
        return answer
    }
}
