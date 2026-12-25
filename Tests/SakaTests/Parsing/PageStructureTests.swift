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
        ("<head></head><noscript><p>x</p></noscript>", "html(head,body(noscript(p)))"),
        ("<head></head><script>s</script><noscript><p>x</p></noscript>", "html(head(script),body(noscript(p)))"),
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
