import Foundation

// MARK: - PaintPass

struct PaintPass {
    let scene: PaintScene
    var caches: [PaintCacheStore]

    mutating func paint(
        _ frame: Int,
        into ops: inout [DisplayOp],
        session: inout PaintSession
    ) {
        var open: [OpenPaintNode] = []
        if let root: OpenPaintNode = enter(PaintPlace(frame: frame, index: 0), into: &ops, session: &session) {
            open.append(root)
        }
        while let last: Int = open.indices.last {
            guard let child: PaintPlace = open[last].contents.children.popNext() else {
                let done: OpenPaintNode = open.removeLast()
                if done.closing != nil {
                    leave(done, node: scene.frames[done.place.frame].nodes[done.place.index], into: &ops)
                }
                continue
            }
            if let node: OpenPaintNode = enter(child, into: &ops, session: &open[last].contents.session) {
                open.append(node)
            }
        }
    }

    // MARK: - Walk

    private mutating func enter(
        _ place: PaintPlace,
        into ops: inout [DisplayOp],
        session: inout PaintSession
    ) -> OpenPaintNode? {
        let frame: Int = place.frame
        let index: Int = place.index
        let node: PaintNode = scene.frames[frame].nodes[index]
        let rect: Rect = node.geometry.rect
        let epoch: UInt = session.epoch
        let styleRevision: UInt64 = scene.frames[frame].revisions[index]

        switch node.content {
        case .line, .text:
            guard session.window.intersects(rect) || holdsBoxes(node, frame: frame) else {
                profiler.count("paint.nodes.culled")
                return nil
            }
        default:
            break
        }

        let start: Int = ops.count
        profiler.count("paint.nodes", by: 1)

        if case .line(let line) = node.content, line.canCache {
            let cache: LinePaintCache = caches[frame].line(node.links.id)
            let version: LinePaintVersion = LinePaintVersion(
                generation: line.generation,
                style: styleRevision
            )
            if cache.canReuse(epoch: epoch, version: version) {
                cache.append(
                    to: &ops,
                    currentX: node.geometry.frame.left,
                    currentY: node.geometry.frame.top
                )
                profiler.count("paint.cache.hit.lines", by: 1)
                return nil
            }
        }

        let opened: [OpenScope] = openScopes(node, into: &ops, session: &session)
        let ownStart: Int = ops.count

        if shouldPaint(node) {
            if case .block = node.content {
                let origin: Point = Point(x: node.geometry.frame.left, y: node.geometry.frame.top)
                let key: PaintKey = PaintKey(
                    width: node.geometry.frame.right - node.geometry.frame.left,
                    height: node.geometry.frame.bottom - node.geometry.frame.top,
                    epoch: epoch,
                    revision: styleRevision
                )
                let cache: PaintCache = caches[frame].block(node.links.id)
                if cache.canReuse(key: key) {
                    cache.append(to: &ops, origin: origin)
                    profiler.count("paint.cache.hit.blocks", by: 1)
                } else {
                    emit(node, into: &ops)
                    var stored: PaintCache = cache
                    stored.store(items: Array(ops[ownStart...]), key: key, origin: origin)
                    caches[frame].setBlock(stored, for: node.links.id)
                    profiler.count("paint.cache.store.blocks", by: 1)
                }
            } else {
                emit(node, into: &ops)
            }
        }
        profiler.count("paint.own.items", by: ops.count - ownStart)

        var inside: PaintSession = session
        if !opened.isEmpty { inside = session.with(epoch: epoch, window: node.surface.effects.windowInside(session.window)) }
        let contents: OpenPaintContents = openContents(node, frame: frame, into: &ops, session: &inside)
        let closes: Bool = !opened.isEmpty || contents.scope != .none || hasClosingContent(node)
        let open: OpenPaintNode = OpenPaintNode(
            place: place,
            closing: closes ? PaintClosing(start: start, scopes: opened) : nil,
            contents: contents
        )
        guard contents.children.isEmpty else { return open }
        leave(open, node: node, into: &ops)
        return nil
    }

    private func holdsBoxes(_ node: PaintNode, frame: Int) -> Bool {
        return node.links.children.contains(where: { (child: Int) -> Bool in
            switch scene.frames[frame].nodes[child].content {
            case .block, .embed: return true
            case .document, .line, .text: return false
            }
        })
    }

    private func hasClosingContent(_ node: PaintNode) -> Bool {
        switch node.content {
        case .block(let block): return !block.extras.trailing.isEmpty
        case .line(let line): return line.canCache
        case .document, .text, .embed: return false
        }
    }

    private mutating func leave(_ open: OpenPaintNode, node: PaintNode, into ops: inout [DisplayOp]) {
        guard let closing: PaintClosing = open.closing else { return }
        let frame: Int = open.place.frame

        switch open.contents.scope {
        case .none:
            break
        case .effect:
            ops.append(.endEffect)
        case .iframe:
            if case .embed(.iframe(let iframe)) = node.content {
                closeIframeScopes(node, iframe: iframe, into: &ops)
            }
        }

        if case .block(let block) = node.content, !block.extras.trailing.isEmpty {
            ops.append(contentsOf: block.extras.trailing)
        }

        closeScopes(closing.scopes, node: node, ops: &ops)

        if case .line(let line) = node.content, line.canCache {
            let key: LinePaintKey = LinePaintKey(
                x: node.geometry.frame.left,
                y: node.geometry.frame.top,
                epoch: open.contents.session.epoch,
                version: LinePaintVersion(
                    generation: line.generation,
                    style: scene.frames[frame].revisions[open.place.index]
                )
            )
            var cache: LinePaintCache = caches[frame].line(node.links.id)
            cache.store(items: Array(ops[closing.start...]), key: key)
            caches[frame].setLine(cache, for: node.links.id)
            profiler.count("paint.cache.store.lines", by: 1)
        }
    }

    // MARK: - Contents

    private func openContents(
        _ node: PaintNode,
        frame: Int,
        into ops: inout [DisplayOp],
        session: inout PaintSession
    ) -> OpenPaintContents {
        if case .embed(.iframe(let iframe)) = node.content {
            guard node.surface.style.text.isVisible else { return .none(session: session) }
            openIframeScopes(node, iframe: iframe, into: &ops, session: &session)
            guard let child: Int = iframe.frame else {
                return OpenPaintContents(scope: .iframe, session: session, children: PaintChildren(frame: frame, order: []))
            }
            return OpenPaintContents(
                scope: .iframe,
                session: session.with(epoch: scene.frames[child].epoch, window: iframe.windowInside(session.window)),
                children: PaintChildren(frame: child, order: [0])
            )
        }

        if case .block(let block) = node.content, node.surface.style.layout.overflow == .scroll {
            profiler.count("paint.scroll", by: 1)
            // CSS Overflow 3 §2.3: the scrollport coincides with the padding box,
            // so content scrolls inside the border, never over it.
            let box: Rect = node.geometry.paddingBox
            let scrollport: PaintWindow = .scrollport(box, offset: block.scrollOffset)
            var visible: [Int] = []
            for child in node.links.children {
                let childBox: Rect = scene.frames[frame].nodes[child].geometry.rect
                if childBox.top > scrollport.bottom { break }
                guard scrollport.intersects(childBox) else { continue }
                visible.append(child)
            }
            let radii: CornerRadii = node.surface.style.box.decoration.border.radii
                .inner(in: node.geometry.rect, inset: node.geometry.border)
            let shape: ClipShape = ClipShape(rect: box, radii: radii)
            let scope: EffectScope = session.makeScope(
                .scroll(shape, offset: block.scrollOffset),
                node: node.links.dom,
                animatedTransform: false
            ).placed(rect: shape.rect)
            ops.append(.beginEffect(scope))
            return OpenPaintContents(
                scope: .effect,
                session: session.with(
                    epoch: session.epoch,
                    window: session.window.scrolled(by: block.scrollOffset)
                ),
                children: PaintChildren(frame: frame, order: paintOrder(visible, frame: frame))
            )
        }

        if case .block = node.content,
            node.surface.style.layout.overflow == .hidden
                || node.surface.style.layout.overflow == .clip
        {
            // CSS Overflow 3 §3.2: the overflow clip edge defaults to the padding box.
            let box: Rect = node.geometry.paddingBox
            let radii: CornerRadii = node.surface.style.box.decoration.border.radii
                .inner(in: node.geometry.rect, inset: node.geometry.border)
            let scope: EffectScope = session.makeScope(
                .clip(ClipShape(rect: box, radii: radii)),
                node: node.links.dom,
                animatedTransform: false
            ).placed(rect: box)
            ops.append(.beginEffect(scope))
            return OpenPaintContents(
                scope: .effect,
                session: session,
                children: PaintChildren(frame: frame, order: paintOrder(node.links.children, frame: frame))
            )
        }

        return OpenPaintContents(
            scope: .none,
            session: session,
            children: PaintChildren(frame: frame, order: paintOrder(node.links.children, frame: frame))
        )
    }

    // MARK: - Order

    private func paintOrder(_ children: [Int], frame: Int) -> [Int] {
        let nodes: [PaintNode] = scene.frames[frame].nodes
        guard
            children.contains(where: {
                nodes[$0].surface.style.paintLevel != .flow
            })
        else { return children }
        return children.enumerated()
            .sorted { a, b in
                let levelA: PaintLevel = nodes[a.element].surface.style.paintLevel
                let levelB: PaintLevel = nodes[b.element].surface.style.paintLevel
                return levelA == levelB ? a.offset < b.offset : levelA < levelB
            }
            .map { $0.element }
    }

    private func shouldPaint(_ node: PaintNode) -> Bool {
        if case .block(let block) = node.content { return block.shouldPaint }
        if case .embed = node.content { return node.surface.style.text.isVisible }
        return true
    }
}

// MARK: - Scopes

struct OpenScope {
    let index: Int
    let scope: EffectScope
}
