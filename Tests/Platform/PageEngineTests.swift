import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct PageEngineTests {
    private let group: any ScriptGroup = PlatformServices.backend.makeScriptGroup()

    private func page() throws -> any ScriptEngine {
        return try opened(PlatformServices.backend.makePageEngine(in: group, watching: nil))
    }

    private func opened(_ engine: any ScriptEngine) throws -> any ScriptEngine {
        try engine.openScope(ScriptScope(source: "return { global: this };"))
        return engine
    }

    private func offer(_ engine: any ScriptEngine, to reader: any ScriptEngine) {
        reader.define("offered", { () -> ScriptValue in .scope(of: engine) })
        reader.setGlobal("placed", .scope(of: engine))
    }

    // MARK: - Unrelated pages

    @Test func anUnrelatedPageNeverGetsTheGlobalOfAnother() throws {
        let bank: any ScriptEngine = try page()
        let advert: any ScriptEngine = try page()
        let frames: [any ScriptEngine] = [bank, try opened(bank.makeRelated()), try opened(bank.makeRelated().makeRelated())]
        for frame: any ScriptEngine in frames {
            try frame.run("var secret = 'secret'")
            offer(frame, to: advert)
            #expect(try advert.evaluate("typeof offered() + typeof placed") == "undefinedundefined")
            offer(advert, to: frame)
            #expect(try frame.evaluate("typeof offered() + typeof placed") == "undefinedundefined")
        }
    }

    @Test func whatAPageChangesStaysInThatPage() throws {
        let one: any ScriptEngine = try page()
        let other: any ScriptEngine = try page()
        try one.run("var mine = 1; Array.prototype.added = 1; Object.prototype.toString = function () { return 'changed'; }; JSON = null;")
        #expect(try other.evaluate("typeof mine + typeof [].added + String({}) + typeof JSON.parse") == "undefinedundefined[object Object]function")
    }

    // MARK: - Related pages

    @Test func relatedPagesStillShareObjects() throws {
        let outer: any ScriptEngine = try page()
        let inner: any ScriptEngine = try opened(outer.makeRelated())
        try inner.run("var shared = { n: 7 }")
        offer(inner, to: outer)
        try outer.run("offered().global.shared.n += placed.global.shared.n")
        #expect(try inner.evaluate("shared.n") == 14)
    }

    // MARK: - Closing a page

    @Test func aClosedPageLetsGoOfItsFunctionsWhileOthersStayOpen() async throws {
        final class Token {}
        let open: any ScriptEngine = try page()
        weak var released: Token?
        do {
            let token: Token = Token()
            released = token
            let closed: any ScriptEngine = PlatformServices.backend.makePageEngine(in: group, watching: nil)
            let scope: ScriptScope = ScriptScope(source: "return { hold: hold };")
            scope.define("hold", { () -> Bool in token === token })
            try closed.openScope(scope)
        }
        for _ in 0..<100 where released != nil {
            try open.run("for (var i = 0, junk = []; i < 100000; i++) junk.push({ i: i }); junk = null;")
            try await Task.sleep(nanoseconds: 2_000_000)
        }
        #expect(released == nil)
        #expect(try open.evaluate("1 + 1") == 2)
    }
}
