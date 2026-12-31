import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct DOMDataTests {
    @Test func payloadsHaveValueSemantics() {
        let element: ElementData = ElementData(tag: "p", attributes: ["id": "a"])
        var copy: ElementData = element
        copy.tag = "div"
        copy.list.set("id", "b")
        #expect(element.tag == "p")
        #expect(element.attributes["id"] == "a")

        let text: DOMTextData = DOMTextData(text: "hello")
        var textCopy: DOMTextData = text
        textCopy.text = "bye"
        #expect(text.text == "hello")
    }

    @Test func payloadsStayWithinFourStoredProperties() {
        #expect(storedPropertyCount(DOMBase(epoch: StyleEpoch())) <= 4)
        #expect(storedPropertyCount(DOMState()) <= 4)
        #expect(storedPropertyCount(DOMFlags()) <= 4)
        #expect(storedPropertyCount(ElementData(tag: "p", attributes: [:])) <= 4)
        #expect(storedPropertyCount(DOMTextData(text: "")) <= 4)
        #expect(storedPropertyCount(DOMSideTables()) <= 4)
        #expect(storedPropertyCount(ImageTable()) <= 4)
        #expect(storedPropertyCount(EmbedTable()) <= 4)
        #expect(storedPropertyCount(CanvasTable()) <= 4)
        #expect(storedPropertyCount(NodeIndex()) <= 4)
    }

    @Test func sideTablesStartEmptyAndStoreByNodeID() throws {
        var tables: DOMSideTables = DOMSideTables()
        #expect(tables.images.images.isEmpty)
        #expect(tables.images.backgrounds.isEmpty)
        #expect(tables.images.backgroundSources.isEmpty)
        #expect(tables.embeds.frames.isEmpty)
        #expect(tables.embeds.frameSources.isEmpty)
        #expect(tables.embeds.canvases.contexts.isEmpty)
        #expect(tables.scrollOffsets.isEmpty)

        let id: NodeID = NodeID(raw: 7)
        let image: any BrowserImage = makeTestImage()
        let frame: Frame = BrowserTab(tabHeight: 600, tabWidth: 800).rootFrame
        let frameID: FrameID = frame.links.id
        let canvas: CanvasRenderingContext2D = try #require(
            CanvasRenderingContext2D(width: 1, height: 1, scale: 1)
        )

        tables.images.images[id] = PageImage(image: image, isReadable: true)
        tables.images.backgroundSources[id] = "background.png"
        tables.embeds.frames[id] = frameID
        tables.embeds.frameSources[id] = "frame.html"
        tables.embeds.canvases.contexts[id] = canvas
        tables.scrollOffsets[id] = 42

        #expect(tables.images.images[id]?.image === image)
        #expect(tables.images.backgroundSources[id] == "background.png")
        #expect(tables.embeds.frames[id] == frameID)
        #expect(tables.embeds.frameSources[id] == "frame.html")
        #expect(tables.embeds.canvases.contexts[id] === canvas)
        #expect(tables.scrollOffsets[id] == 42)
    }

    @Test func kindSwitchesAreExhaustive() {
        let element: DOMKind = .element(ElementData(tag: "p", attributes: [:], checkedness: true))
        let text: DOMKind = .text(DOMTextData(text: "hello"))
        let comment: DOMKind = .comment(DOMCommentData(data: "$?"))
        #expect(describe(element) == "element:p checked:true")
        #expect(describe(text) == "text:hello")
        #expect(describe(comment) == "comment:$?")
        #expect(describe(.fragment(DOMFragmentData(host: nil, mode: .closed))) == "fragment:closed")
        #expect(describe(.doctype(DOMDoctypeData(name: "html", publicID: "", systemID: ""))) == "doctype:html")
    }

    private func describe(_ kind: DOMKind) -> String {
        switch kind {
        case .element(let data):
            return "element:\(data.tag) checked:\(data.isChecked)"
        case .text(let data):
            return "text:\(data.text)"
        case .comment(let data):
            return "comment:\(data.data)"
        case .fragment(let data):
            return "fragment:\(data.mode)"
        case .doctype(let data):
            return "doctype:\(data.name)"
        }
    }

    private func storedPropertyCount<T>(_ value: T) -> Int {
        return Mirror(reflecting: value).children.count
    }
}
