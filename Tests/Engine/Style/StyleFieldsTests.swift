import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
@MainActor
struct StyleFieldsTests {

    @Test func sameValueDoesNotMark() {
        var (node, tree, block) = makeStyleFixture()
        node.dom.apply(["width": "10px"], for: node.id)
        consumeStyle(&tree, of: node.dom)
        tree.setFieldClean(.width, 10, for: block)

        node.dom.set(.length(10), for: .width, of: node.id)
        consumeStyle(&tree, of: node.dom)
        #expect(!tree.isDirty(.width, at: block))
    }

    @Test func differentValueMarks() {
        var (node, tree, block) = makeStyleFixture()
        node.dom.apply(["width": "10px"], for: node.id)
        consumeStyle(&tree, of: node.dom)
        tree.setFieldClean(.width, 10, for: block)

        node.dom.set(.length(20), for: .width, of: node.id)
        consumeStyle(&tree, of: node.dom)
        #expect(tree.isDirty(.width, at: block))
    }

    @Test func absentPropertyStillMarks() {
        var (node, tree, block) = makeStyleFixture()
        tree.setFieldClean(.width, 0, for: block)
        #expect(node.style.computed.box.size.width == nil)

        node.dom.set(.length(20), for: .width, of: node.id)
        consumeStyle(&tree, of: node.dom)

        #expect(tree.isDirty(.width, at: block))
    }

    @Test func removingAPropertyMarksTheLayoutField() {
        var (node, tree, block) = makeStyleFixture()
        node.dom.apply(["width": "10px"], for: node.id)
        consumeStyle(&tree, of: node.dom)
        tree.setFieldClean(.width, 10, for: block)

        node.dom.apply(["height": "5px"], for: node.id)
        consumeStyle(&tree, of: node.dom)
        #expect(tree.isDirty(.width, at: block))
    }

    @Test func paintOnlyChangeDoesNotMark() {
        var (node, tree, block) = makeStyleFixture()
        tree.setFieldClean(.width, 10, for: block)

        node.dom.apply(["color": "red"], for: node.id)
        consumeStyle(&tree, of: node.dom)

        #expect(!tree.isDirty(.width, at: block))
    }

    @Test func identicalApplyDoesNotMark() {
        var (node, tree, block) = makeStyleFixture()
        node.dom.apply(["width": "10px"], for: node.id)
        consumeStyle(&tree, of: node.dom)
        tree.setFieldClean(.width, 10, for: block)

        profiler.reset()
        node.dom.apply(["width": "10px"], for: node.id)
        consumeStyle(&tree, of: node.dom)

        #expect(!tree.isDirty(.width, at: block))
        #expect((profiler.snapshot()["style.fields.changed"]?.count ?? 0) == 0)
    }

    @Test func mutateMarksTheLayoutField() {
        var (node, tree, block) = makeStyleFixture()
        tree.setFieldClean(.width, 10, for: block)

        node.dom.mutateStyle(of: node.id) { $0.box.size.width = .px(30) }
        consumeStyle(&tree, of: node.dom)

        #expect(tree.isDirty(.width, at: block))
    }

    @Test func aRevisionIsAppliedOnce() {
        var (node, tree, block) = makeStyleFixture()
        node.dom.set(.length(20), for: .width, of: node.id)
        consumeStyle(&tree, of: node.dom)
        tree.setFieldClean(.width, 20, for: block)

        consumeStyle(&tree, of: node.dom)

        #expect(!tree.isDirty(.width, at: block))
    }

    @Test func applyStoresTypedValues() {
        var style: StyleFields = StyleFields()
        var marks: StyleMarks = StyleMarks()
        #expect(style.computed == .initial)

        style.apply(["width": "10px", "height": "5px"], marks: &marks)
        #expect(style.computed.box.size.width == .px(10))
        #expect(style.computed.box.size.height == .px(5))

        style.apply(["width": "10px"], marks: &marks)
        #expect(style.computed.box.size.height == nil)
    }

    @Test func rebuildDoesNotDuplicateDependents() {
        var (node, tree, _) = makeStyleFixture()
        let key: FieldKey = .style(node.id, .width)

        tree.dependencies.rebuild(from: tree)
        let first: Int = tree.dependencies.count(of: key)
        tree.dependencies.rebuild(from: tree)

        #expect(first == 1)
        #expect(tree.dependencies.count(of: key) == 1)
    }

    @Test func applyBumpsRevisionOnceWhenValuesChange() {
        var style: StyleFields = StyleFields()
        var marks: StyleMarks = StyleMarks()
        let before: UInt64 = style.revision

        style.apply(["width": "10px", "height": "5px"], marks: &marks)

        #expect(style.revision == before + 1)
    }

    @Test func identicalApplyDoesNotBumpRevision() {
        var style: StyleFields = StyleFields()
        var marks: StyleMarks = StyleMarks()
        style.apply(["width": "10px"], marks: &marks)
        let before: UInt64 = style.revision

        style.apply(["width": "10px"], marks: &marks)

        #expect(style.revision == before)
    }

    @Test func typedWriteBumpsRevisionOnlyWhenValueChanges() {
        var style: StyleFields = StyleFields()
        var marks: StyleMarks = StyleMarks()
        let before: UInt64 = style.revision

        style.set(.length(10), for: .width, marks: &marks)
        #expect(style.revision == before + 1)

        let afterFirstWrite: UInt64 = style.revision
        style.set(.length(10), for: .width, marks: &marks)
        #expect(style.revision == afterFirstWrite)

        style.set(.length(20), for: .width, marks: &marks)
        #expect(style.revision == afterFirstWrite + 1)
    }

    @Test func removingAValueBumpsRevision() {
        var style: StyleFields = StyleFields()
        var marks: StyleMarks = StyleMarks()
        style.apply(["width": "10px", "height": "5px"], marks: &marks)
        let before: UInt64 = style.revision

        style.apply(["width": "10px"], marks: &marks)

        #expect(style.revision == before + 1)
    }
}

@MainActor
private func makeStyleFixture() -> (DOMRef, LayoutTree, LayoutID) {
    let dom: DOMTree = DOMTree()
    var tree: LayoutTree = LayoutTree(dom: dom)
    let blockID: LayoutID = tree.append(
        kind: .block(BlockData()),
        dom: dom.root,
        parent: tree.rootID,
        previous: nil
    )
    for field in [LayoutField.zoom, .x, .y, .width, .inlineContent, .children] {
        tree.markUsed(field, at: blockID)
    }
    tree.dependencies.rebuild(from: tree)
    return (dom.ref(dom.root), tree, blockID)
}

@MainActor
private func consumeStyle(_ tree: inout LayoutTree, of dom: DOMTree) {
    tree.refreshInputs(LayoutInputsBuilder.build(dom: dom))
    tree.consumeStyleChanges()
}
