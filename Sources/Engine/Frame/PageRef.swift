// MARK: - PageRef

struct PageRef: Hashable, Sendable {
    let frame: FrameID
    let document: DocumentID
}
