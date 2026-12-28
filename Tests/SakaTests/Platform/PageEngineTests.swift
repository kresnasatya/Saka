import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct PageEngineTests {
    private func page() -> any ScriptEngine {
        return PlatformServices.backend.makePageEngine(watching: nil)
    }

    private func offer(_ engine: any ScriptEngine, to reader: any ScriptEngine) {
        reader.define("offered", { () -> ScriptGlobal in ScriptGlobal(engine: engine) })
        reader.setGlobal("placed", .global(engine))
    }

    // MARK: - Unrelated pages

    @Test func anUnrelatedPageNeverGetsTheGlobalOfAnother() throws {
        let bank: any ScriptEngine = page()
        let advert: any ScriptEngine = page()
        let frames: [any ScriptEngine] = [bank, bank.makeRelated(), bank.makeRelated().makeRelated()]
        for frame: any ScriptEngine in frames {
            try frame.run("var secret = 'secret'")
            offer(frame, to: advert)
            #expect(try advert.evaluate("typeof offered() + typeof placed") == "undefinedundefined")
            offer(advert, to: frame)
            #expect(try frame.evaluate("typeof offered() + typeof placed") == "undefinedundefined")
        }
    }

    @Test func whatAPageChangesStaysInThatPage() throws {
        let one: any ScriptEngine = page()
        let other: any ScriptEngine = page()
        try one.run("var mine = 1; Array.prototype.added = 1; Object.prototype.toString = function () { return 'changed'; }; JSON = null;")
        #expect(try other.evaluate("typeof mine + typeof [].added + String({}) + typeof JSON.parse") == "undefinedundefined[object Object]function")
    }

    // MARK: - Related pages

    @Test func relatedPagesStillShareObjects() throws {
        let outer: any ScriptEngine = page()
        let inner: any ScriptEngine = outer.makeRelated()
        try inner.run("var shared = { n: 7 }")
        offer(inner, to: outer)
        try outer.run("offered().shared.n += placed.shared.n")
        #expect(try inner.evaluate("shared.n") == 14)
    }

    // MARK: - Closing a page

    @Test func aClosedPageLetsGoOfItsFunctionsWhileOthersStayOpen() async throws {
        final class Token {}
        let open: any ScriptEngine = page()
        weak var released: Token?
        do {
            let token: Token = Token()
            released = token
            let closed: any ScriptEngine = page()
            closed.define("hold", { () -> Bool in token === token })
        }
        for _ in 0..<100 where released != nil {
            try open.run("for (var i = 0, junk = []; i < 100000; i++) junk.push({ i: i }); junk = null;")
            try await Task.sleep(nanoseconds: 2_000_000)
        }
        #expect(released == nil)
        #expect(try open.evaluate("1 + 1") == 2)
    }
}
