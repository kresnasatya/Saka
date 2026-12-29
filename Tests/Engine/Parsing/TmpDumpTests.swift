import Foundation
import Testing
@testable import Engine
@Suite @MainActor struct TmpDumpTests { @Test func dump() throws {
  let list: [Any] = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/cases.json"))) as! [Any]
  let out: [String] = list.map { h in
    let parser: HTMLParser = (h as? String).map({ HTMLParser(body: $0, isScripting: false) }) ?? HTMLParser(fragment: (h as! [String])[1], context: (h as! [String])[0], isScripting: false)
    let dom: DOMTree = parser.parse(); return dom.descendants(of: dom.root, tag: "body").first.map({ HTMLSerializer.inner(of: dom.ref($0)) }) ?? "" }
  try JSONEncoder().encode(out).write(to: URL(fileURLWithPath: "/tmp/cases.saka")) } }
