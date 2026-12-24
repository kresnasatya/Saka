import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct CharacterReferenceTests {
    private func text(_ html: String, in tag: String = "p") throws -> String {
        let dom: DOMTree = HTMLParser(body: html).parse()
        let element: DOMRef = try #require(treeToList(DOMRef(id: dom.root, dom: dom)).first(where: { $0.element?.tag == tag }))
        return element.children.compactMap({ $0.text?.text }).joined()
    }

    private func attribute(_ value: String) throws -> String {
        let dom: DOMTree = HTMLParser(body: "<a x=\"\(value)\">b</a>").parse()
        let link: ElementRef = try #require(treeToList(DOMRef(id: dom.root, dom: dom)).compactMap({ $0.element }).first(where: { $0.tag == "a" }))
        return try #require(link.attributes["x"])
    }

    // MARK: - Names

    @Test(arguments: [
        ("&amp;&lt;&gt;&quot;&apos;", "&<>\"'"), ("a&nbsp;b", "a\u{A0}b"), ("&copy;&reg;&trade;", "©®™"), ("&rarr;&hellip;&mdash;", "→…—"),
        ("&eacute;&Eacute;", "éÉ"), ("&amp;lt;", "&lt;"), ("&amp;amp;", "&amp;"), ("&shy;", "\u{AD}"), ("&CounterClockwiseContourIntegral;", "∳"),
        ("&NotEqualTilde;", "≂̸"), ("x &amp; y", "x & y"),
    ])
    func namesAreDecoded(html: String, expected: String) throws {
        #expect(try text("<p>\(html)</p>") == expected)
    }

    // HTML §13.2.5.78: a few old names work without a semicolon, and the longest name wins.
    @Test(arguments: [
        ("&copy 2026", "© 2026"), ("&notit;", "¬it;"), ("&notin;", "∉"), ("&ampx", "&x"), ("&AMP", "&"), ("AT&T", "AT&T"), ("a && b", "a && b"),
        ("&nope;", "&nope;"), ("&rarr", "&rarr"), ("&;", "&;"), ("&", "&"), ("& amp;", "& amp;"), ("&Amp;", "&Amp;"),
    ])
    func unfinishedAndUnknownNames(html: String, expected: String) throws {
        #expect(try text("<p>\(html)</p>") == expected)
    }

    // MARK: - Numbers

    // HTML §13.2.5.84: zero, surrogates, and numbers past the last code point become U+FFFD,
    // and 0x80 to 0x9F mean their windows-1252 characters.
    @Test(arguments: [
        ("&#39;&#x27;&#X27;", "'''"), ("&#8212;", "—"), ("&#x1F600;", "😀"), ("&#65 &#x42", "A B"), ("&#0;", "\u{FFFD}"), ("&#xD800;", "\u{FFFD}"),
        ("&#x110000;", "\u{FFFD}"), ("&#99999999999999999999;", "\u{FFFD}"), ("&#150;", "–"), ("&#x80;", "€"), ("&#x81;", "\u{81}"),
        ("&#;", "&#;"), ("&#x;", "&#x;"), ("&#", "&#"), ("&#xg;", "&#xg;"),
    ])
    func numbersAreDecoded(html: String, expected: String) throws {
        #expect(try text("<p>\(html)</p>") == expected)
    }

    // MARK: - Attributes

    // HTML §13.2.5.78: in an attribute, an old name before "=" or a letter or digit is left alone.
    @Test(arguments: [
        ("/?a=1&amp;b=2", "/?a=1&b=2"), ("/?a=1&copy=2", "/?a=1&copy=2"), ("/?a=1&copyx", "/?a=1&copyx"), ("/?a=1&copy", "/?a=1©"),
        ("/?a=1&copy;=2", "/?a=1©=2"), ("&quot;Inter&quot;", "\"Inter\""), ("&#39;", "'"), ("/?a=1&b=2", "/?a=1&b=2"),
    ])
    func attributesAreDecoded(value: String, expected: String) throws {
        #expect(try attribute(value) == expected)
    }

    // MARK: - Where they do not apply

    @Test(arguments: ["script", "style"])
    func rawTextIsLeftAlone(tag: String) throws {
        #expect(try text("<\(tag)>a &lt; b &amp;&amp; '&copy'</\(tag)><p>x</p>", in: tag) == "a &lt; b &amp;&amp; '&copy'")
    }

    @Test func decodedMarkupStaysText() throws {
        let dom: DOMTree = HTMLParser(body: "<p>&lt;b&gt;x&lt;/b&gt;</p>").parse()

        #expect(!treeToList(DOMRef(id: dom.root, dom: dom)).contains(where: { $0.element?.tag == "b" }))
        #expect(try text("<title>Q&amp;A</title>", in: "title") == "Q&A")
    }

    @Test func pageSourceShowsReferencesAsWritten() throws {
        let source: String = HTMLSyntaxHighlighter(body: "<p title=\"&quot;\">a&amp;b&nbsp;</p>").highlight()
        let dom: DOMTree = HTMLParser(body: source).parse()
        let shown: String = treeToList(DOMRef(id: dom.root, dom: dom)).compactMap({ $0.text?.text }).joined()

        #expect(shown == "<p title=\"&quot;\">a&amp;b&nbsp;</p>")
    }
}
