import JavaScriptCore
import Testing

@testable import Engine
@testable import Platform
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct ScriptGroupTests {
    private func group(of frame: Frame) throws -> JSContextGroupRef {
        let engine: JSCScriptEngine = try #require(frame.js.engine as? JSCScriptEngine)
        return engine.group
    }

    @Test(arguments: IframePage.Child.allCases)
    func framesOfOneTabShareAGroup(child: IframePage.Child) async throws {
        try await IframePage.open(child) { (page: IframePage) in
            let outer: JSContextGroupRef = try group(of: page.tab.rootFrame)
            let inner: JSContextGroupRef = try group(of: page.child)
            #expect(outer == inner)
        }
    }

    @Test func twoTabsHaveTheirOwnGroups() async throws {
        var engines: [JSCScriptEngine] = []
        for _ in 0..<2 {
            try await ScriptedSite(files: ["/": "<html><body></body></html>"]).open { (tab: BrowserTab) in
                engines.append(try #require(tab.rootFrame.js.engine as? JSCScriptEngine))
            }
        }
        #expect(engines[0].group != engines[1].group)
    }
}
