import Testing

@testable import Engine

@MainActor
struct PageLayoutTests {
    private func makeLayout() -> PageLayout {
        return PageLayout(LayoutTree(dom: DOMTree()))
    }

    private func nodes(_ edits: [LayoutEdit]) -> [UInt32] {
        return edits.compactMap({ (edit: LayoutEdit) -> UInt32? in
            guard case .childrenChanged(let id) = edit else { return nil }
            return id.raw
        })
    }

    @Test func editsAreKeptOnlyWhileRecordingAndTakenOnceInOrder() {
        var layout: PageLayout = makeLayout()
        layout.record(.childrenChanged(NodeID(raw: 1)))
        layout.startRecordingEdits()
        layout.record(.childrenChanged(NodeID(raw: 3)))
        layout.record(.childrenChanged(NodeID(raw: 2)))

        #expect(nodes(layout.takeRecordedEdits()) == [3, 2])
        layout.record(.childrenChanged(NodeID(raw: 4)))
        #expect(layout.takeRecordedEdits().isEmpty)
    }

    @Test func anEditInACopyDoesNotReachTheOriginal() {
        var layout: PageLayout = makeLayout()
        layout.startRecordingEdits()
        var copy: PageLayout = layout
        copy.record(.childrenChanged(NodeID(raw: 1)))
        copy.tree.note(.iframeViewport(node: NodeID(raw: 1), width: 1, height: 1))

        #expect(layout.takeRecordedEdits().isEmpty)
        #expect(layout.tree.takeEffects().isEmpty)
    }

    @Test func aFinishedTreeReplacesTheOldOneAndKeepsTheEdits() {
        var layout: PageLayout = makeLayout()
        layout.startRecordingEdits()
        layout.record(.childrenChanged(NodeID(raw: 1)))
        var finished: LayoutTree = layout.tree
        let added: LayoutID = finished.append(kind: .block(BlockData()), dom: NodeID(raw: 0), parent: finished.rootID, previous: nil)

        let retired: LayoutTree = layout.install(finished)

        #expect(layout.tree.contains(added))
        #expect(!retired.contains(added))
        #expect(nodes(layout.takeRecordedEdits()) == [1])
    }
}
