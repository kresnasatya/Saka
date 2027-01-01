import Foundation

// MARK: - FloatLayoutPass

extension LayoutTree {
    func blockFloating(_ id: LayoutID) -> LayoutStyle.Floating {
        guard !hasExtraNodes(id) else { return .none }
        return domView(id).style.computed.layout.position.floating
    }

    func isOutOfFlow(_ node: LayoutDOMView) -> Bool {
        let position: LayoutStyle.Positioning = node.style.computed.layout.position
        return position.kind == .absolute || position.floating.side != .none
    }

    /// CSS 2.1 §9.5.2: `clear` looks at every earlier float in the same block
    /// formatting context, including floats under other parents.
    func floatBottom(before id: LayoutID, clearing clear: LayoutStyle.ClearSide) -> CGFloat? {
        return earlierFloats(before: id, where: { clear.clears($0.side) }).map({ $0.rect.bottom }).max()
    }

    func floatPlacer(for id: LayoutID, top: CGFloat) -> FloatPlacer {
        guard let parent: LayoutID = parentID(of: id) else {
            return FloatPlacer(earlier: [], left: 0, right: 0)
        }
        let left: CGFloat = x(parent)
        return FloatPlacer(
            earlier: earlierFloats(before: id, where: { $0.rect.bottom > top }),
            left: left,
            right: left + width(parent)
        )
    }

    func floatPlacer(inside block: LayoutID, top: CGFloat, own: [FloatBox]) -> FloatPlacer {
        let left: CGFloat = x(block)
        let outside: [FloatBox] = !hasExtraNodes(block) && establishesFormattingContext(block)
            ? []
            : earlierFloats(before: block, where: { $0.rect.bottom > top })
        return FloatPlacer(earlier: outside + own, left: left, right: left + width(block))
    }

    func floatContext(for id: LayoutID) -> [FloatBox] {
        if !hasExtraNodes(id), establishesFormattingContext(id) { return [] }
        let top: CGFloat = y(id)
        return earlierFloats(before: id, where: { $0.rect.bottom > top }).sorted(by: { a, b in
            if a.rect.top != b.rect.top { return a.rect.top < b.rect.top }
            return a.rect.left < b.rect.left
        })
    }

    func floatExclusions(for id: LayoutID) -> FloatExclusions {
        if !hasExtraNodes(id), establishesFormattingContext(id) { return .none }
        let left: CGFloat = x(id)
        let right: CGFloat = left + width(id)
        let top: CGFloat = y(id)
        var boxes: [FloatBox] = earlierFloats(before: id, where: { box in
            box.rect.bottom > top && intrudes(box, left: left, right: right)
        })
        guard !boxes.isEmpty else { return .none }
        boxes.sort(by: { a, b in
            if a.rect.top != b.rect.top { return a.rect.top < b.rect.top }
            return a.rect.left < b.rect.left
        })
        // CSS 2.1 §10.8.1: every line is at least as tall as the block's strut,
        // so no band a line is checked against is shorter than that.
        let strut: CGFloat = lineExtent(of: lineStyleOwner(of: id), zoom: zoom(id)).height
        return FloatExclusions(boxes: boxes, left: left, right: right, strut: strut)
    }

    private func earlierFloats(before id: LayoutID, where include: (FloatBox) -> Bool) -> [FloatBox] {
        let registered: [LayoutID: FloatBox] = self[document: rootID].floats.boxes
        guard !registered.isEmpty else { return [] }
        var root: LayoutID? = nil
        var boxes: [FloatBox] = []
        for (float, box) in registered where float != id && include(box) {
            guard contains(float), precedes(float, id) else { continue }
            if root == nil { root = formattingRoot(of: id) }
            guard formattingRoot(of: float) == root else { continue }
            boxes.append(box)
        }
        return boxes
    }

    mutating func noteWrapped(_ id: LayoutID, _ boxes: [FloatBox]) -> Bool {
        let old: [FloatBox] = self[document: rootID].floats.wrapped[id] ?? []
        guard old != boxes else { return false }
        self[document: rootID].floats.wrapped[id] = boxes.isEmpty ? nil : boxes
        return true
    }

    mutating func notePositioned(_ id: LayoutID, _ readsFloats: Bool) {
        if readsFloats {
            self[document: rootID].floats.positioned.insert(id)
        } else if !self[document: rootID].floats.positioned.isEmpty {
            self[document: rootID].floats.positioned.remove(id)
        }
    }

    mutating func recordFloatBox(_ id: LayoutID) {
        let side: LayoutStyle.FloatSide = blockFloating(id).side
        let old: FloatBox? = self[document: rootID].floats.boxes[id]
        let box: FloatBox? = side == .none ? nil : FloatBox(side: side, rect: marginBox(id))
        guard old != box else { return }
        self[document: rootID].floats.boxes[id] = box
        markMoved(floatReaders(after: id))
        if let box {
            markBlocksBeside(box, after: id)
        }
    }

    mutating func markReadersOfDroppedFloats(_ dropped: [LayoutID], parent: LayoutID) {
        let floats: Dictionary<LayoutID, FloatBox>.Keys = self[document: rootID].floats.boxes.keys
        guard !floats.isEmpty else { return }
        let droppedSet: Set<LayoutID> = Set(dropped)
        guard floats.contains(where: { isInside($0, droppedSet) }) else { return }
        markMoved(floatReaders(inOrAfter: parent))
    }

    // CSS 2.1 §9.5: a float shortens the lines of what comes after it, so a float that changes places with
    // its siblings changes which lines those are.
    mutating func restartReorderedFloats(from old: [LayoutID], to new: [LayoutID], in parent: LayoutID) {
        let floats: Dictionary<LayoutID, FloatBox>.Keys = self[document: rootID].floats.boxes.keys
        guard !floats.isEmpty else { return }
        let reordered: Set<LayoutID> = Self.reordered(from: old, to: new)
        guard !reordered.isEmpty else { return }
        let inner: [LayoutID] = floats.filter({ isInside($0, reordered) })
        guard !inner.isEmpty else { return }
        let readers: [LayoutID] = floatReaders(inOrAfter: parent)
        for float: LayoutID in inner { self[document: rootID].floats.boxes[float] = nil }
        markMoved(inner + readers)
    }

    private static func reordered(from old: [LayoutID], to new: [LayoutID]) -> Set<LayoutID> {
        let before: Set<LayoutID> = Set(old)
        let after: Set<LayoutID> = Set(new)
        let pairs: [(LayoutID, LayoutID)] = Array(zip(old.filter({ after.contains($0) }), new.filter({ before.contains($0) })))
        return Set(pairs.filter({ $0.0 != $0.1 }).map({ $0.0 }))
    }

    // CSS 2.1 §9.4.1: a box that becomes or stops being absolutely positioned changes which
    // floats the blocks inside it and after it are beside.
    mutating func restartFloats(around box: LayoutID) {
        let floats: Dictionary<LayoutID, FloatBox>.Keys = self[document: rootID].floats.boxes.keys
        guard !floats.isEmpty else { return }
        let inner: [LayoutID] = floats.filter({ $0 != box && isInside($0, [box]) })
        let layer: LayoutID? = absoluteLayer(around: box)
        let readers: [LayoutID] = floatReaders(where: { reader in
            isInside(reader, [box]) || (precedes(box, reader) && absoluteLayer(around: reader) == layer)
        })
        for float: LayoutID in inner { self[document: rootID].floats.boxes[float] = nil }
        markMoved(inner + readers)
    }

    static let formattingContextProperties: StylePropertySet = [.overflow, .display, .contentVisibility]

    // CSS 2.1 §9.4.1: a box whose overflow becomes "visible", or stops being so, lets floats out or keeps them in.
    // CSS Grid 1 §5.1: so does a box that starts or stops being a grid.
    mutating func restartChangedContexts() {
        guard !self[document: rootID].floats.boxes.isEmpty else { return }
        for (node, changes): (NodeID, StylePropertySet) in inputs.styleChanges where !changes.isDisjoint(with: Self.formattingContextProperties) {
            guard let box: LayoutID = primaryLayout(for: node).flatMap({ blockBox(of: $0) }) else { continue }
            restartFloats(around: box)
            markField(.y, at: box)
        }
    }

    func blockBox(of id: LayoutID) -> LayoutID? {
        var box: LayoutID = id
        while !isBlock(box) {
            guard let parent: LayoutID = parentID(of: box) else { return nil }
            box = parent
        }
        return domID(of: box) == domID(of: id) ? box : nil
    }

    mutating func pruneFloatRegistry() {
        var registry: FloatRegistry = self[document: rootID].floats
        guard !registry.boxes.isEmpty || !registry.positioned.isEmpty || !registry.wrapped.isEmpty || !registry.anchors.isEmpty else {
            return
        }
        let floatCount: Int = registry.boxes.count
        registry.boxes = registry.boxes.filter({ contains($0.key) })
        registry.positioned = registry.positioned.filter({ contains($0) && isBlock($0) })
        registry.wrapped = registry.wrapped.filter({ contains($0.key) && isBlock($0.key) })
        registry.anchors = registry.anchors.filter({ contains($0.key) })
        self[document: rootID].floats = registry
        guard registry.boxes.count < floatCount else { return }
        markMoved(floatReaders(where: { _ in true }))
    }

    func isPositionedByFloats(_ id: LayoutID) -> Bool {
        return self[document: rootID].floats.positioned.contains(id)
    }

    /// CSS 2.1 §9.4.1: floats, absolutely positioned boxes, and blocks whose
    /// overflow is not visible start a new block formatting context. Saka
    /// also starts one at the root element.
    func establishesFormattingContext(_ id: LayoutID) -> Bool {
        guard let parent: LayoutID = parentID(of: id), isBlock(parent) else { return true }
        // CSS Grid 1 §5.1 and §6.1: a grid and each of its items keep floats inside and outside apart.
        if placesOwnChildren(parent) || placesOwnChildren(id) { return true }
        guard !hasExtraNodes(id) else { return false }
        let layout: LayoutStyle = domView(id).style.computed.layout
        return layout.position.floating.side != .none
            || layout.position.kind == .absolute
            || layout.position.kind == .fixed
            || layout.overflow != .visible
            // CSS Containment 2 §3.3: layout containment
            || layout.skipsContents(tag: inputs.tag(domID(of: id)))
            || inputs.isInlineBox(domID(of: id))
    }

    // MARK: - Helpers

    private func absoluteLayer(around id: LayoutID) -> LayoutID? {
        guard !self[document: rootID].absolutes.isEmpty else { return nil }
        var current: LayoutID? = parentID(of: id)
        while let node: LayoutID = current {
            if isOutOfFlow(node) { return node }
            current = parentID(of: node)
        }
        return nil
    }

    private func floatReaders(where include: (LayoutID) -> Bool) -> [LayoutID] {
        let registry: FloatRegistry = self[document: rootID].floats
        var readers: [LayoutID] = registry.positioned.filter({ contains($0) && include($0) })
        for reader in registry.wrapped.keys where contains(reader) && include(reader) {
            readers.append(reader)
        }
        return readers
    }

    private func floatReaders(after float: LayoutID) -> [LayoutID] {
        let layer: LayoutID? = absoluteLayer(around: float)
        return floatReaders(where: { (reader: LayoutID) -> Bool in
            branchesBefore(float, reader) && absoluteLayer(around: reader) == layer
        })
    }

    private func floatReaders(inOrAfter parent: LayoutID) -> [LayoutID] {
        let layer: LayoutID? = isOutOfFlow(parent) ? parent : absoluteLayer(around: parent)
        return floatReaders(where: { reader in
            guard reader != parent else { return false }
            return isInside(reader, [parent]) || (precedes(parent, reader) && absoluteLayer(around: reader) == layer)
        })
    }

    private mutating func markMoved(_ readers: [LayoutID]) {
        for reader in readers {
            markField(.y, at: reader)
        }
    }

    func isInside(_ id: LayoutID, _ nodes: Set<LayoutID>) -> Bool {
        var current: LayoutID? = id
        while let node: LayoutID = current {
            if nodes.contains(node) { return true }
            current = parentID(of: node)
        }
        return false
    }

    private mutating func markBlocksBeside(_ box: FloatBox, after float: LayoutID) {
        var current: LayoutID = float
        while let parent: LayoutID = parentID(of: current), isBlock(parent) {
            var isAfter: Bool = false
            for sibling in childrenIDs(of: parent) {
                if sibling == current {
                    isAfter = true
                } else if isAfter, !markBeside(sibling, box) {
                    break
                }
            }
            if establishesFormattingContext(parent) { return }
            current = parent
        }
    }

    private mutating func markBeside(_ root: LayoutID, _ box: FloatBox) -> Bool {
        var pending: [LayoutID] = [root]
        while let id: LayoutID = pending.popLast() {
            guard isBlock(id), hasExtraNodes(id) || !isOutOfFlow(domView(id)) else { continue }
            guard isUsed(.y, at: id), isUsed(.height, at: id) else { continue }
            let top: CGFloat = storedOuterTop(id)
            if top >= box.rect.bottom {
                if id == root { return false }
                continue
            }
            let children: [LayoutID] = childrenIDs(of: id)
            let isContext: Bool = !hasExtraNodes(id) && establishesFormattingContext(id)
            if !isContext, storedCGFloat(.y, at: id) + storedCGFloat(.height, at: id) < box.rect.top { continue }
            let hasFlowBlock: Bool = children.contains(where: { isBlock($0) && (hasExtraNodes($0) || !isOutOfFlow(domView($0))) })
            if isContext || !hasFlowBlock {
                markField(.y, at: id)
            } else {
                pending.append(contentsOf: children.reversed())
            }
        }
        return true
    }

    private func storedOuterTop(_ id: LayoutID) -> CGFloat {
        let top: CGFloat = storedCGFloat(.y, at: id)
        guard !hasExtraNodes(id), !holdsReplacedElement(id) else { return top }
        let box: BoxStyle = domView(id).style.computed.box
        return top - max(0, box.spacing.margin.top + box.paddingAndBorder.top) * storedCGFloat(.zoom, at: id)
    }

    func formattingRoot(of id: LayoutID) -> LayoutID? {
        var current: LayoutID? = parentID(of: id)
        while let node: LayoutID = current, isBlock(node) {
            if establishesFormattingContext(node) { return node }
            current = parentID(of: node)
        }
        return nil
    }

    private func precedes(_ a: LayoutID, _ b: LayoutID) -> Bool {
        var current: LayoutID = a
        while let parent: LayoutID = parentID(of: current), !isInside(b, [parent]) {
            guard childrenIDs(of: parent).contains(current) else { return false }
            current = parent
        }
        return branchesBefore(a, b)
    }

    private func branchesBefore(_ a: LayoutID, _ b: LayoutID) -> Bool {
        let pathA: [LayoutID] = ancestorPath(a)
        let pathB: [LayoutID] = ancestorPath(b)
        var depth: Int = 0
        while depth < pathA.count, depth < pathB.count, pathA[depth] == pathB[depth] {
            depth += 1
        }
        guard depth > 0, depth < pathA.count, depth < pathB.count else { return false }
        let siblings: [LayoutID] = childrenIDs(of: pathA[depth - 1])
        guard let indexA: Int = siblings.firstIndex(of: pathA[depth]),
            let indexB: Int = siblings.firstIndex(of: pathB[depth])
        else { return false }
        return indexA < indexB
    }

    private func ancestorPath(_ id: LayoutID) -> [LayoutID] {
        var path: [LayoutID] = [id]
        var current: LayoutID = id
        while let parent: LayoutID = parentID(of: current) {
            path.append(parent)
            current = parent
        }
        path.reverse()
        return path
    }

    private func intrudes(_ box: FloatBox, left: CGFloat, right: CGFloat) -> Bool {
        switch box.side {
        case .left: return box.rect.right > left
        case .right: return box.rect.left < right
        case .none: return false
        }
    }

    private func marginBox(_ id: LayoutID) -> Rect {
        let margin: EdgeInsets = domView(id).style.computed.box.spacing.margin.scaled(by: zoom(id))
        return blockSelfRect(id).outset(by: margin)
    }
}
