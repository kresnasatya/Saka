import Foundation

// MARK: - DocumentLayoutPass

extension LayoutTree {
    func documentLayoutNeeded(_ id: LayoutID, counting: Bool = true) -> Bool {
        if hasDirtyDescendants(at: id) {
            if counting {
                profiler.count("layout.dirtyDescendants")
            }
            return true
        }
        if isDirty(.zoom, at: id)
            || isDirty(.x, at: id)
            || isDirty(.y, at: id)
            || isDirty(.width, at: id)
            || isDirty(.height, at: id)
        {
            return true
        }
        return isDirty(.children, at: id)
    }

    mutating func layoutDocument(
        viewport: Size,
        zoom: CGFloat,
        pageZoom: CGFloat
    ) {
        let root: LayoutID = rootID
        profiler.measure("layout.dependencies.consumeStyleChanges", {
            consumeStyleChanges()
            refreshContainingBlocks()
            setViewportHeight(viewport.height)
            restartChangedContexts()
        })
        defer {
            clearStyleChanges()
        }
        let needed: Bool = profiler.measure("layout.document.needed", {
            documentLayoutNeeded(root)
        })
        guard needed else { return }
        pruneFloatRegistry()
        defer {
            setDirtyDescendants(false, at: root)
        }

        profiler.measure("layout.document.root", {
            setField(.zoom, zoom, for: root)
            self[document: root].pageZoom = pageZoom

            let dom: NodeID = domID(of: root)
            let child: LayoutID
            if let existing: LayoutID = childrenIDs(of: root).first,
                isBlock(existing),
                domID(of: existing) == dom
            {
                child = existing
            } else {
                child = makeBlock(dom: dom, parent: root, previous: nil)
            }
            setChildrenField([child], of: root)

            let margin: Size = self[document: root].page.margin
            setField(.width, viewport.width - 2 * margin.width * zoom, for: root)
            setField(.x, margin.width * zoom, for: root)
            setField(.y, margin.height * zoom, for: root)

            profiler.measure("layout.document.child", {
                layout(child)
                layoutAbsoluteBoxes(in: root)
            })

            markUsed(.height, at: root)
            setField(.height, boxHeight(child), for: root)
        })
    }
}
