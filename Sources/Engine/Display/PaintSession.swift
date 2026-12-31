struct PaintSession {
    let document: DocumentID
    let epoch: UInt
    let window: PaintWindow
    private let scopes: PaintScopeAllocator

    init(document: DocumentID, paint: UInt, epoch: UInt, window: PaintWindow) {
        self.init(document: document, epoch: epoch, window: window, scopes: PaintScopeAllocator(paint: paint))
    }

    private init(document: DocumentID, epoch: UInt, window: PaintWindow, scopes: PaintScopeAllocator) {
        self.document = document
        self.epoch = epoch
        self.window = window
        self.scopes = scopes
    }

    func with(window: PaintWindow) -> PaintSession {
        return PaintSession(document: document, epoch: epoch, window: window, scopes: scopes)
    }

    func entering(_ frame: PaintFrame, window: PaintWindow) -> PaintSession {
        return PaintSession(document: frame.document, epoch: frame.epoch, window: window, scopes: scopes)
    }

    func makeScope(_ kind: EffectKind, node: NodeID?, animatedTransform: Bool) -> EffectScope {
        return EffectScope(
            id: scopes.next(),
            kind: kind,
            placement: EffectPlacement(
                rect: Rect(left: 0, top: 0, right: 0, bottom: 0),
                node: node.map({ NodeKey(document: document, node: $0) }),
                animatedTransform: animatedTransform
            )
        )
    }
}

// MARK: - PaintScopeAllocator

private final class PaintScopeAllocator {
    private let paint: UInt
    private var made: Int = 0

    init(paint: UInt) {
        self.paint = paint
    }

    func next() -> EffectScopeID {
        let ordinal: Int = made
        made += 1
        return EffectScopeID(paint: paint, ordinal: ordinal)
    }
}
