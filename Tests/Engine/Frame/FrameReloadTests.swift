import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct FrameReloadTests {
    private let rules: String = """
        html { width: 600px; }
        body { display: block; }
        p { display: block; }
        """

    @Test func replacingTheDocumentRebuildsInsteadOfReusingTheOldTree() {
        let page: LayoutTestPage = LayoutTestPage(
            html: #"<p id="p">one</p>"#,
            rules: rules
        )
        #expect(page.frame.document != nil)

        page.frame.replaceDOM(HTMLParser(body: #"<p id="p">two</p>"#).parse())
        page.frame.setNeedsLayout()
        page.frame.render()

        let document: LayoutTree = page.frame.document!
        let words: [String] = treeToList(document, document.rootID)
            .filter({ document.isText($0) })
            .map({ document.textString($0) })
        #expect(words.contains("two"))
        #expect(!words.contains("one"))
    }

    @Test func aReplacedDocumentLosesItsLayout() throws {
        let page: LayoutTestPage = LayoutTestPage(html: #"<p id="p">one</p>"#, rules: rules)
        let old: ElementRef = try #require(page.firstElement(id: "p"))
        try #require(old.ref.layoutID != nil)

        page.frame.replaceDOM(HTMLParser(body: "<p>two</p>").parse())

        #expect(old.ref.layoutID == nil)
    }

    @Test func aClosedPageFreesItsDocument() {
        weak var released: DOMTree?
        do {
            let page: LayoutTestPage = LayoutTestPage(html: "<p>one</p>", rules: rules)
            released = page.frame.dom
            #expect(page.frame.document != nil)
        }

        #expect(released == nil)
    }
}
