import Foundation

// MARK: - PaintDocument

final class PaintDocument: @unchecked Sendable {
    let id: DocumentID
    let nodes: PaintNodes
    let marks: PaintMarks
    let media: PaintMedia

    init(id: DocumentID, nodes: PaintNodes, marks: PaintMarks, media: PaintMedia) {
        self.id = id
        self.nodes = nodes
        self.marks = marks
        self.media = media
    }

    var root: PaintNodeRef { ref(NodeID(index: nodes.snapshot.root)) }

    func ref(_ id: NodeID) -> PaintNodeRef {
        return PaintNodeRef(id: id, page: self)
    }
}

// MARK: - PaintNodes

struct PaintNodes {
    let snapshot: StyleSnapshot
    let styles: [StyleFields]
}

// MARK: - PaintMarks

struct PaintMarks {
    let scrollOffsets: [NodeID: CGFloat]
    let index: NodeIndex
    let transformed: Set<NodeID>
    let selection: TextSelection?
}

// MARK: - PaintMedia

struct PaintMedia {
    let images: ImageTable
    let canvases: [NodeID: PaintCanvas]
    let frames: [NodeID: FrameID]
}
