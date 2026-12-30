import Foundation
import Testing

@testable import Engine
@testable import TestSupport

// HTML §3.1.4
@Suite(.serialized)
@MainActor
struct LastModifiedTests {
    private static let format: String = """
        function text(d) { function two(n) { return String(n).padStart(2, '0'); } return [two(d.getMonth() + 1), two(d.getDate()), d.getFullYear()].join('/') + ' ' + [two(d.getHours()), two(d.getMinutes()), two(d.getSeconds())].join(':'); }
        function isNow(s) { return /^\\d\\d\\/\\d\\d\\/\\d{4} \\d\\d:\\d\\d:\\d\\d$/.test(s) && Math.abs(new Date(s) - Date.now()) < 5000; }
        """

    @Test func itIsTheDateTheServerSent() async throws {
        try await open(["last-modified": "Sat, 07 Mar 2020 04:05:09 GMT"]) { js in
            #expect(js.evaluate("document.lastModified === text(new Date('2020-03-07T04:05:09Z'))") == true)
            #expect(js.evaluate("document.lastModified = 'x'; document.lastModified === text(new Date('2020-03-07T04:05:09Z'))") == true)
            #expect(js.evaluate("isNow(document.implementation.createHTMLDocument('').lastModified)") == true)
        }
    }

    @Test(arguments: [[:], ["last-modified": "yesterday"], ["last-modified": ""]])
    func withoutAUsableDateItIsNow(headers: [String: String]) async throws {
        try await open(headers) { js in
            #expect(js.evaluate("isNow(document.lastModified)") == true)
        }
    }

    @Test func aBlankFrameAnswersWithTheTime() async throws {
        try await open(["last-modified": "Sat, 07 Mar 2020 04:05:09 GMT"]) { js in
            #expect(js.evaluate("isNow(document.querySelector('iframe').contentDocument.lastModified)") == true)
        }
    }

    private func open(_ headers: [String: String], _ check: (JSRuntime) -> Void) async throws {
        let site: ScriptedSite = ScriptedSite(files: ["/": "<html><body><iframe></iframe></body></html>"], pageHeaders: headers)
        try await site.open { tab in
            tab.rootFrame.js.run(script: "setUp", code: Self.format)
            check(tab.rootFrame.js)
        }
    }
}
