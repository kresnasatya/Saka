import Foundation
import Testing

@testable import Engine

@Suite struct XMLTagScannerTests {
    @Test func reportsStartsAndEndsInOrder() throws {
        #expect(try tags("<a>text<B/></a >") == [
            .start(name: "a", attributes: [:]), .start(name: "B", attributes: [:]), .end, .end,
        ])
    }

    @Test func readsAttributesInEitherQuote() throws {
        #expect(try tags("<a viewBox = \"0 > 1\"\n b='\"'/>") == [
            .start(name: "a", attributes: ["viewBox": "0 > 1", "b": "\""]), .end,
        ])
    }

    @Test(arguments: [
        ("&lt;&gt;&amp;&quot;&apos;", "<>&\"'"), ("&#65;&#x42;", "AB"), ("&amp;lt;", "&lt;"),
        ("&custom; & &", "&custom; & &"), ("&#x110000;&#;", "&#x110000;&#;"),
    ])
    func decodesReferences(written: String, expected: String) throws {
        #expect(try tags("<a b=\"\(written)\"/>").first == .start(name: "a", attributes: ["b": expected]))
    }

    @Test(arguments: [
        "<?xml version=\"1.0\"?>", "\u{FEFF}", "<!-- <b> -->", "<!DOCTYPE svg PUBLIC \"-//W3C//DTD>\" \"x\">",
        "<!DOCTYPE svg [ <!ENTITY ns \"http://a/>\"> <!-- it's ]> --> ]>",
    ])
    func skipsEverythingBeforeTheRoot(prolog: String) throws {
        #expect(try tags(prolog + "<a/>") == [.start(name: "a", attributes: [:]), .end])
    }

    @Test func skipsCommentsAndCharacterDataInside() throws {
        #expect(try tags("<a><!-- <b> --><![CDATA[ </a> ]]><?php <c> ?></a>") == [.start(name: "a", attributes: [:]), .end])
    }

    @Test func stopsAfterTheRootCloses() throws {
        #expect(try tags("<a/><b>") == [.start(name: "a", attributes: [:]), .end])
    }

    @Test(arguments: [
        "<", "<a", "<a>", "<a><b></a>", "</a>", "<a b/>", "<a b=c/>", "<a b=\"c/>", "<a/ >", "<a><!-- ", "<a><![CDATA[ ", "< a/>",
        "<!DOCTYPE a [", "<a></a", "<?xml",
    ])
    func rejectsMalformedInput(source: String) {
        #expect(throws: XMLTagScanner.Malformed.self, performing: { try tags(source) })
    }

    private func tags(_ source: String) throws -> [XMLTag] {
        var scanner: XMLTagScanner = XMLTagScanner(Data(source.utf8))
        var tags: [XMLTag] = []
        while let tag: XMLTag = try scanner.next() { tags.append(tag) }
        return tags
    }
}
