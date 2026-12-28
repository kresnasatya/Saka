import Testing

@testable import Engine

// HTML §4.12.3 and §13.2.6.4.4
@Suite
@MainActor
struct TemplateParsingTests {
    @Test(arguments: [
        ("<body><template><p>a<b>c</b></template>d", "<head></head><body><template><p>a<b>c</b></p></template>d</body>"),
        ("<body><template><template>a</template>b</template>", "<body><template><template>a</template>b</template></body>"),
        ("<body><p>a<template><p>b</template>c", "<body><p>a<template><p>b</p></template>c</p></body>"),
        ("<body><ul><li>a<template><li>b</template>c</ul>", "<body><ul><li>a<template><li>b</li></template>c</li></ul></body>"),
        ("<body><b>a<template>x</b>y</template>c</b>", "<body><b>a<template>xy</template>c</b></body>"),
        ("<body><div><template></div>x</template>y</div>z", "<body><div><template>x</template>y</div>z</body>"),
        ("<body></template>a", "<body>a</body>"), ("<body><template><tr><td>a</template>", "<body><template><tr><td>a</td></tr></template></body>"),
        ("<head><template><p>a</p></template><title>t</title></head><body>b", "<head><template><p>a</p></template><title>t</title></head><body>b</body>"),
        ("<head></head><template>a</template><body>b", "<head><template>a</template></head><body>b</body>"),
        ("<body><template><script>if (a < b) c();</script></template>", "<body><template><script>if (a < b) c();</script></template></body>"),
        ("<body><template>a", "<body><template>a</template></body>"),
    ])
    func contentsAreKeptApart(html: String, expected: String) throws {
        let dom: DOMTree = HTMLParser(body: html).parse()
        #expect(HTMLSerializer.inner(of: dom.ref(dom.root)).replacingOccurrences(of: "<head></head>", with: "") == expected.replacingOccurrences(of: "<head></head>", with: ""))
        for template: NodeID in dom.descendants(of: dom.root, tag: "template") {
            #expect(dom.children(of: template).isEmpty)
            #expect(dom.templateContents(of: template) != nil)
        }
    }

    @Test func aPageHoldsTheContentsAndContentsHoldTheirTemplate() throws {
        let dom: DOMTree = HTMLParser(body: "<body><template><i>a</i></template>").parse()
        let template: NodeID = try #require(dom.descendants(of: dom.root, tag: "template").first)
        let contents: NodeID = try #require(dom.templateContents(of: template))
        #expect(dom.release(keeping: []) == [])
        #expect(!dom.isConnected(contents) && dom.ownerDocument(of: contents) != nil && dom.ownerDocument(of: template) == nil)
        dom.remove(template, from: try #require(dom.parent(of: template)))
        #expect(dom.release(keeping: dom.children(of: contents)) == [])
        #expect(Set(dom.release(keeping: [])).isSuperset(of: [template, contents]))
    }

    @Test func aTemplateCannotGoIntoItself() throws {
        let dom: DOMTree = HTMLParser(body: "<body><template><i>a</i></template>").parse()
        let template: NodeID = try #require(dom.descendants(of: dom.root, tag: "template").first)
        let contents: NodeID = try #require(dom.templateContents(of: template))
        dom.append(template, to: try #require(dom.children(of: contents).first))
        #expect(dom.isConnected(template))
    }

    @Test func aCopyInAnotherPageHasItsOwnContents() throws {
        let source: DOMTree = HTMLParser(body: "<body><template><i>a</i><template>b</template></template>").parse()
        let dom: DOMTree = DOMTree()
        let moved: [(old: NodeID, new: NodeID)] = dom.copy(try #require(source.descendants(of: source.root, tag: "template").first), from: source)
        #expect(HTMLSerializer.markup(of: dom.ref(try #require(moved.first).new)) == "<template><i>a</i><template>b</template></template>")
        #expect(moved.count == 7)
    }
}
