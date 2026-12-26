import Testing

@testable import Engine

@Suite
@MainActor
struct PageStructureTests {
    // MARK: - Every page has a body

    @Test(arguments: [
        ("", "html(body)"),
        ("<html></html>", "html(body)"),
        ("<!DOCTYPE html><html><head></head></html>", "html(head,body)"),
        ("<head><title>t</title><script>s</script></head>", "html(head(title,script),body)"),
        ("<html><head><title>t</title><script>s</script>", "html(head(title,script),body)"),
        ("<title>t</title>", "html(head(title),body)"),
        ("<html><head></head><body></body></html>", "html(head,body)"),
        ("<html><body><p>x</p></body></html>", "html(body(p))"),
        ("<p>x</p>", "html(body(p))"),
    ])
    func aPageWithoutABodyGetsOne(html: String, expected: String) {
        #expect(structure(html) == expected)
    }

    // MARK: - After the head

    @Test(arguments: [
        ("<head><title>t</title></head><script>s</script>", "html(head(title,script),body)"),
        ("<head></head><script>s</script><style>s</style><link rel=x><meta charset=x></html>", "html(head(script,style,link,meta),body)"),
        ("<head></head><script>s</script><p>x</p><script>s</script>", "html(head(script),body(p,script))"),
        ("<head></head><script>s</script><body class=c><p>x</p></body>", "html(head(script),body(p))"),
        ("<head></head>\n<script>s</script>\n<body><p>x</p></body>", "html(head(script),body(p))"),
        ("<head></head><noscript><p>x</p></noscript>", "html(head,body(noscript))"),
        ("<head></head><script>s</script><noscript><p>x</p></noscript>", "html(head(script),body(noscript))"),
        ("<head></head><p>x</p>", "html(head,body(p))"),
    ])
    func whatBelongsInTheHeadGoesToTheOneThatIsThere(html: String, expected: String) {
        #expect(structure(html) == expected)
    }

    // MARK: - After the body

    @Test(arguments: [
        ("<head></head><body><p>x</p></body><script>s</script>", "html(head,body(p,script))"),
        ("<body><p>x</p></body></html><script>s</script>", "html(body(p,script))"),
        ("<body><p>x</p></body></html><div>late</div>\n<style>s</style>", "html(body(p,div,style))"),
        ("<body><p>x</p></body></html>\n", "html(body(p))"),
    ])
    func whatComesAfterTheBodyGoesIntoIt(html: String, expected: String) {
        #expect(structure(html) == expected)
    }

    @Test func textAfterTheBodyGoesIntoIt() throws {
        let dom: DOMTree = HTMLParser(body: "<body><p>x</p></body></html>late").parse()
        let body: NodeID = try #require(dom.children(of: dom.root).first)
        #expect(dom.children(of: dom.root).count == 1)
        #expect(dom.children(of: body).last.flatMap({ dom.text($0)?.text }) == "late")
    }

    // MARK: - Elements that hold only text

    @Test(arguments: [
        ("<head><style>@media (width <= 720px) { p { color: red } }</style></head><body><p>x</p></body>", "html(head(style),body(p))"),
        ("<head><style>a > b { content: '<div>' } /* </p> */</style></head><body><p>x</p></body>", "html(head(style),body(p))"),
        ("<head><STYLE type=x>a<b</STYLE\n><title>1 < 2</title></head><body><p>x</p></body>", "html(head(style,title),body(p))"),
        ("<head><style\nmedia=all>a<b</style></head><p>x</p>", "html(head(style),body(p))"),
        ("<body><textarea><b>not bold</b></textarea><p>x</p></body>", "html(body(textarea,p))"),
        ("<body><iframe><p>old</p></iframe><p>x</p></body>", "html(body(iframe,p))"),
        ("<head><style>a</stylex>b</style></head><p>x</p>", "html(head(style),body(p))"),
        ("<body><svg><title>a</title><style>b</style><g></g></svg><p>x</p></body>", "html(body(svg(title,style,g),p))"),
        ("<head><style>a < b", "html(head(style),body)"),
        ("<head><noscript><link rel=stylesheet href=a.css><style>p {}</style></noscript></head><p>x</p>", "html(head(noscript),body(p))"),
        ("<body><noscript><img src=a.png><p>old</p></noscript><p>x</p></body>", "html(body(noscript,p))"),
        ("<body><p>a<noscript><div>b</div></noscript></p><p>x</p></body>", "html(body(p(noscript),p))"),
        ("<body><noscript><p>never closed", "html(body(noscript))"),
    ])
    func markupInsideThemIsText(html: String, expected: String) {
        #expect(structure(html) == expected)
    }

    @Test(arguments: [
        ("<style>a < b &amp; c</style>", "style", "a < b &amp; c"), ("<title>a < b &amp; c</title>", "title", "a < b & c"),
        ("<textarea><b>&lt;</b></textarea>", "textarea", "<b><</b>"), ("<script>if (a < b && c) '</p>'</script>", "script", "if (a < b && c) '</p>'"),
    ])
    func theirTextIsKept(html: String, tag: String, expected: String) throws {
        let dom: DOMTree = HTMLParser(body: html).parse()
        let element: NodeID = try #require(dom.descendants(of: dom.root, tag: tag).first)
        #expect(dom.children(of: element).compactMap({ dom.text($0)?.text }).joined() == expected)
    }

    // MARK: - Helpers

    private func structure(_ html: String) -> String {
        let dom: DOMTree = HTMLParser(body: html).parse()
        return structure(of: dom.root, in: dom)
    }

    private func structure(of id: NodeID, in dom: DOMTree) -> String {
        let children: [String] = dom.children(of: id).filter({ dom.isElement($0) }).map({ structure(of: $0, in: dom) })
        return (dom.tag(of: id) ?? "") + (children.isEmpty ? "" : "(" + children.joined(separator: ",") + ")")
    }
}
