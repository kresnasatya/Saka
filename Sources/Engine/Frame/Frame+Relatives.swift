// MARK: - Frame relatives

extension Frame {
    // HTML §7.3.1.5 "document-tree child navigables": in the order of their elements.
    var childFrames: [Frame] {
        guard let tab: TabContent else { return [] }
        let children: [(path: [Int], frame: Frame)] = tab.allFrames.compactMap({ (frame: Frame) -> (path: [Int], frame: Frame)? in
            guard frame.links.parent == links.id, let element: NodeID = frame.links.element else { return nil }
            return (dom.treeIndexPath(of: element), frame)
        })
        return children.sorted(by: { $0.path.lexicographicallyPrecedes($1.path) }).map(\.frame)
    }

    // HTML §7.2.2.1
    var windowName: String { tab?.history.windowName(of: links.id) ?? "" }

    func setWindowName(_ name: String) {
        tab?.history.setWindowName(name, of: links.id)
        parentFrame?.js?.defineFrames()
    }

    func isInside(_ other: Frame) -> Bool {
        var ancestor: Frame? = parentFrame
        while let current: Frame = ancestor {
            if current === other { return true }
            ancestor = current.parentFrame
        }
        return false
    }

    // HTML §7.4.2.4 "allowed by sandboxing to navigate"
    func mayNavigate(_ target: Frame) -> Bool {
        if target === self || target.isInside(self) { return true }
        return !sandbox.contains(target.parentFrame == nil ? .topNavigation : .navigation)
    }

    // HTML §4.8.5 "shared attribute processing steps for iframe and frame elements": a page is
    // not loaded again inside itself.
    func isOpenHereOrAbove(_ url: WebURL) -> Bool {
        let address: Substring = url.toString().prefix(while: { $0 != "#" })
        var current: Frame? = self
        while let frame: Frame = current {
            if frame.url?.toString().prefix(while: { $0 != "#" }) == address { return true }
            current = frame.parentFrame
        }
        return false
    }
}
