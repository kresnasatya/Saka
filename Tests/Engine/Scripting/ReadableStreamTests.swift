import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ReadableStreamTests {
    private static let helpers: String = """
        var log = [];
        function source(chunks) {
          return new ReadableStream({ start: function (c) { chunks.forEach(function (x) { c.enqueue(x); }); c.close(); } });
        }
        async function all(stream) { var got = []; for await (var chunk of stream) got.push(chunk); return got.join(); }
        async function nameOf(call) { try { await call(); return 'none'; } catch (error) { return error.name || String(error); } }
        function turn() { return new Promise(function (resolve) { setTimeout(resolve, 5); }); }

        """

    // MARK: - Reading

    @Test func chunksComeOutInOrderAndThenItIsDone() async {
        #expect(await result("""
            var s = source(['a', 'b']), r = s.getReader(), first = await r.read(), second = await r.read(), last = await r.read();
            await r.closed;
            return [s.locked, first.value, first.done, second.value, last.value, last.done, Object.keys(last).join('+')].join();
        """) == "true,a,false,b,,true,value+done")
    }

    @Test func aReadWaitsForTheChunk() async {
        #expect(await result("""
            var c, r = new ReadableStream({ start: function (x) { c = x; } }).getReader();
            var one = r.read(), two = r.read(), three = r.read();
            c.enqueue(1); c.enqueue(2); c.close();
            return [(await one).value, (await two).value, (await three).done].join();
        """) == "1,2,true")
    }

    @Test func aSourceIsAskedOnlyForWhatIsNeeded() async {
        #expect(await result("""
            var pulls = 0, s = new ReadableStream({ pull: function (c) { c.enqueue(++pulls); } }, { highWaterMark: 3 });
            await turn(); log.push(pulls);
            var r = s.getReader(); await r.read(); await turn(); log.push(pulls);
            var lazy = 0, l = new ReadableStream({ pull: function (c) { lazy++; c.enqueue('x'); } }, { highWaterMark: 0 });
            await turn(); log.push(lazy);
            await l.getReader().read(); log.push(lazy);
            return log.join();
        """) == "3,4,0,1")
    }

    @Test func pullIsNotCalledAgainBeforeItHasFinished() async {
        #expect(await result("""
            var running = 0, most = 0, n = 0;
            var s = new ReadableStream({ pull: async function (c) { most = Math.max(most, ++running); await turn(); if (++n < 4) c.enqueue(n); else c.close(); running--; } }, { highWaterMark: 2 });
            return await all(s) + '|' + most;
        """) == "1,2,3|1")
    }

    @Test func theStrategyMeasuresChunks() async {
        #expect(await result("""
            var c; new ReadableStream({ start: function (x) { c = x; } }, new ByteLengthQueuingStrategy({ highWaterMark: 10 }));
            log.push(c.desiredSize); c.enqueue(new Uint8Array(4)); log.push(c.desiredSize); c.enqueue(new Uint8Array(9)); log.push(c.desiredSize);
            c.close(); log.push(c.desiredSize);
            var d; new ReadableStream({ start: function (x) { d = x; } }, new CountQueuingStrategy({ highWaterMark: 2 }));
            d.enqueue('long text'); log.push(d.desiredSize); d.error(1); log.push(d.desiredSize);
            return log.join();
        """) == "10,6,-3,-3,1,")
    }

    @Test func aReaderCanBeReleasedAndReplaced() async {
        #expect(await result("""
            var c, s = new ReadableStream({ start: function (x) { c = x; } }), r = s.getReader();
            var waiting = nameOf(function () { return r.read(); }); r.releaseLock(); r.releaseLock();
            log.push(s.locked, await waiting, await nameOf(function () { return r.read(); }), await nameOf(function () { return r.closed; }));
            c.enqueue('kept'); log.push((await new ReadableStreamDefaultReader(s).read()).value);
            return log.join();
        """) == "false,TypeError,TypeError,TypeError,kept")
    }

    // MARK: - Cancelling and errors

    @Test func cancelTellsTheSourceAndDropsWhatIsWaiting() async {
        #expect(await result("""
            var s = new ReadableStream({ start: function (c) { c.enqueue('dropped'); }, cancel: function (why) { log.push('cancel ' + why + ' ' + (this.mark === 7)); }, mark: 7 });
            log.push(await s.cancel('enough')); log.push((await s.getReader().read()).done); log.push(await nameOf(function () { return s.cancel(); }));
            var f = new ReadableStream({ cancel: function () { throw new RangeError('x'); } }); log.push(await nameOf(function () { return f.cancel(); }));
            return log.join('|');
        """) == "cancel enough true||true|TypeError|RangeError")
    }

    @Test(arguments: [
        "start: function (c) { c.enqueue(1); c.error(new RangeError('x')); }", "start: function () { return Promise.reject(new RangeError('x')); }",
        "pull: function () { throw new RangeError('x'); }", "pull: function () { return Promise.reject(new RangeError('x')); }",
    ])
    func anErrorReachesEveryReader(member: String) async {
        #expect(await result("""
            var s = new ReadableStream({ \(member) }); await turn(); var r = s.getReader();
            return [await nameOf(function () { return r.read(); }), await nameOf(function () { return r.closed; }), await nameOf(function () { return r.cancel(); })].join();
        """) == "RangeError,RangeError,RangeError")
    }

    @Test(arguments: [
        ("new ReadableStream(null)", "TypeError"), ("new ReadableStream(1)", "TypeError"), ("new ReadableStream({ pull: 1 })", "TypeError"), ("new ReadableStream({ type: 'x' })", "TypeError"),
        ("new ReadableStream({ type: 'bytes' })", "TypeError"), ("new ReadableStream({}, { highWaterMark: -1 })", "RangeError"), ("new ReadableStream({}, { highWaterMark: NaN })", "RangeError"),
        ("new ReadableStream({}, { size: 1 })", "TypeError"), ("new ReadableStream({ start: function () { throw new EvalError('x'); } })", "EvalError"), ("ReadableStream()", "TypeError"),
        ("var s = source([]); s.getReader(); s.getReader()", "TypeError"), ("var s = source([]); s.getReader(); s.tee()", "TypeError"), ("var s = source([]); s.getReader(); return s.cancel()", "TypeError"),
        ("source([]).getReader({ mode: 'byob' })", "TypeError"), ("source([]).getReader({ mode: 'x' })", "TypeError"), ("new ReadableStreamDefaultReader({})", "TypeError"),
        ("new ReadableStreamDefaultController()", "TypeError"), ("return ReadableStream.prototype.cancel.call({})", "TypeError"), ("ReadableStream.prototype.locked", "TypeError"),
        ("new ReadableStream({ start: function (c) { c.close(); c.close(); } })", "TypeError"), ("new ReadableStream({ start: function (c) { c.close(); c.enqueue(1); } })", "TypeError"),
        ("new ReadableStream({ start: function (c) { c.enqueue(1); } }, { size: function () { return -1; } })", "RangeError"),
        ("new ReadableStream({ start: function (c) { c.enqueue(1); } }, { size: function () { throw new EvalError('x'); } })", "EvalError"),
        ("new CountQueuingStrategy()", "TypeError"), ("new CountQueuingStrategy({})", "TypeError"), ("structuredClone(source([]))", "DataCloneError"), ("new ReadableStream()", "none"),
    ])
    func refuses(code: String, expected: String) async {
        #expect(await result("return nameOf(function () { \(code); });") == expected)
    }

    // MARK: - Two readers

    @Test func teeGivesBothTheSameChunks() async {
        #expect(await result("""
            var s = source([1, 2, 3]), both = s.tee(); log.push(s.locked, await all(both[0]), await all(both[1]));
            var e = new ReadableStream({ pull: function (c) { c.error(new RangeError('x')); } }).tee();
            log.push(await nameOf(function () { return all(e[0]); }), await nameOf(function () { return all(e[1]); }));
            return log.join('|');
        """) == "true|1,2,3|1,2,3|RangeError|RangeError")
    }

    @Test func aTeeIsCancelledWhenBothPartsAre() async {
        #expect(await result("""
            var both = new ReadableStream({ cancel: function (why) { log.push('cancel ' + why.join('+')); } }).tee();
            var one = both[0].cancel('a'); await turn(); log.push('one'); var two = both[1].cancel('b'); await one; await two;
            return log.join();
        """) == "one,cancel a+b")
    }

    // MARK: - Loops

    @Test func leavingALoopCancelsTheStream() async {
        #expect(await result("""
            function endless() { var n = 0; return new ReadableStream({ pull: function (c) { c.enqueue(++n); }, cancel: function (why) { log.push('cancel ' + why); } }); }
            var s = endless(); for await (var x of s) { if (x === 3) break; } log.push(x, s.locked);
            var k = endless(); for await (var y of k.values({ preventCancel: true })) { break; } log.push(y, k.locked, (await k.getReader().read()).value);
            return log.join();
        """) == "cancel undefined,3,false,1,false,2")
    }

    // MARK: - Blob

    @Test(arguments: [(0, 0), (5, 1), (70_000, 2), (200_000, 4)])
    func aBlobIsReadInPieces(size: Int, pieces: Int) async {
        #expect(await result("""
            var bytes = new Uint8Array(\(size)).map(function (x, i) { return i % 251; }), chunks = [];
            for await (var chunk of new Blob([bytes]).stream()) chunks.push(chunk);
            var back = new Uint8Array(await new Blob(chunks).arrayBuffer());
            return [chunks.length, chunks.every(function (c) { return c instanceof Uint8Array; }), back.length, back.every(function (x, i) { return x === i % 251; })].join();
        """) == "\(pieces),true,\(size),true")
    }

    @Test func whatIsReadIsACopy() async {
        #expect(await result("""
            var b = new Blob(['abc']); (await b.stream().getReader().read()).value[0] = 0;
            return await b.text() + '|' + await nameOf(function () { return Blob.prototype.stream.call({}); });
        """) == "abc|TypeError")
    }

    @Test func aPageThatReplacesTheMethodsDoesNotBreakIt() async {
        #expect(await result("""
            ReadableStreamDefaultController.prototype.enqueue = ReadableStreamDefaultController.prototype.close = function () { throw new Error('replaced'); };
            ReadableStreamDefaultReader.prototype.read = function () { throw new Error('replaced'); };
            var both = new Blob(['abc']).stream().tee(); await all(both[1]);
            return new TextDecoder().decode((await both[0].values().next()).value);
        """) == "abc")
    }

    // MARK: - Elsewhere

    @Test func workersHaveItToo() async throws {
        try await ScriptedSite(files: ["/": IframePage.inner]).open { tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: """
                var got, w = new Worker(URL.createObjectURL(new Blob(["(async function () { for await (var c of new Blob(['in a worker']).stream()) postMessage(new TextDecoder().decode(c)); })();"])));
                w.onmessage = function (event) { got = event.data; };
            """)
            #expect(await ScriptedSite.wait({ js.evaluate("got === 'in a worker'") == true }))
        }
    }

    // MARK: - Helpers

    private func result(_ code: String) async -> String? {
        let page: ScriptedSite = ScriptedSite(files: ["/": IframePage.inner])
        var answer: String?
        try? await page.open({ tab in
            let js: JSRuntime = tab.rootFrame.js
            js.run(script: "test", code: Self.helpers + "var answer; (async function () { \(code)\n})().then(function (x) { answer = String(x); }, function (e) { answer = 'failed: ' + e; });")
            guard await ScriptedSite.wait({ js.evaluate("answer !== undefined") == true }) else { return }
            answer = js.evaluate("answer")
        })
        return answer
    }
}
