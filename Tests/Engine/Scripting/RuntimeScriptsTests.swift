import Foundation
import Testing

@testable import Engine

@Suite struct RuntimeScriptsTests {
    @Test func everyScriptInTheBundleIsListedOnceAndCanBeRead() throws {
        let files: [URL] = try #require(EngineResources.bundle.urls(forResourcesWithExtension: "js", subdirectory: nil))
        let listed: [String] = RuntimeScripts.shared + RuntimeScripts.page + RuntimeScripts.worker + RuntimeScripts.logs

        #expect(listed.sorted() == files.map({ (file: URL) -> String in file.deletingPathExtension().lastPathComponent }).sorted())
        for file: URL in files {
            let name: String = file.deletingPathExtension().lastPathComponent
            #expect(try RuntimeScripts.source(of: name) == String(contentsOf: file, encoding: .utf8), "\(name)")
        }
    }

    @Test(arguments: RuntimeScripts.shared + RuntimeScripts.page + RuntimeScripts.worker + RuntimeScripts.logs)
    func theMarkOfAFunctionNeverGetsIntoAText(name: String) throws {
        let expression: String = #"(?<=[(,=\[|&!:?] ?|return )/(?![*/])(?:\\.|\[(?:\\.|[^\]\\\n])*\]|[^/\\\n\[])+/"#
        let text: NSRegularExpression = try NSRegularExpression(pattern: expression + #"|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|`(?:\\.|[^`\\])*`"#)
        let code: String = RuntimeScripts.source(of: name).split(separator: "\n").filter({ !$0.drop(while: { $0 == " " }).hasPrefix("//") }).joined(separator: "\n")
        let texts: [String] = text.matches(in: code, range: NSRange(code.startIndex..., in: code)).compactMap({ Range($0.range, in: code).map({ String(code[$0]) }) })
        #expect(texts.filter({ $0.contains(") {") || $0.range(of: #"\bclass( \w+)?( extends \w+)? \{"#, options: .regularExpression) != nil }) == [])
    }
}
