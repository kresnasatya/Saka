import Foundation

// MARK: - BlockLayoutPass

extension LayoutTree {
    // MARK: - Construction

    mutating func makeBlock(
        dom: NodeID,
        parent: LayoutID,
        previous: LayoutID?
    ) -> LayoutID {
        let id: LayoutID = append(
            kind: .block(BlockData()),
            dom: dom,
            parent: parent,
            previous: previous
        )
        setPrimary(id, for: dom)
        initializeBlock(id, extraNodes: [], previous: previous)
        return id
    }

    mutating func makeAnonymousBlock(
        extraNodes: [NodeID],
        parent: LayoutID,
        previous: LayoutID?
    ) -> LayoutID {
        precondition(!extraNodes.isEmpty)
        let id: LayoutID = append(
            kind: .block(BlockData()),
            dom: extraNodes[0],
            parent: parent,
            previous: previous
        )
        initializeBlock(id, extraNodes: extraNodes, previous: previous)
        return id
    }

    mutating private func initializeBlock(
        _ id: LayoutID,
        extraNodes: [NodeID],
        previous: LayoutID?
    ) {
        self[block: id].content.extraNodes = extraNodes
        setPreviousClean(previous, of: id)
        for field in [
            LayoutField.zoom, .x, .y, .width, .inlineContent, .children,
        ] {
            markUsed(field, at: id)
        }
        markAncestorsDirty(from: id)
    }

    func blockExtraNodes(_ id: LayoutID) -> [LayoutDOMView] {
        return self[block: id].content.extraNodes.map({ domView($0) })
    }

    func hasExtraNodes(_ id: LayoutID) -> Bool {
        return !self[block: id].content.extraNodes.isEmpty
    }

    func inlineContentInputs(_ id: LayoutID) -> [FieldKey] {
        let extraNodes: [LayoutDOMView] = blockExtraNodes(id)
        var inputs: [FieldKey] = [
            .layout(id, .zoom),
            .style(domID(of: id), .display),
            .style(domID(of: id), .position),
            .style(lineStyleOwner(of: id), .direction),
            .style(lineStyleOwner(of: id), .textAlign),
        ]
        if extraNodes.isEmpty {
            if domView(id).style.computed.layout.display.inner == .flex {
                inputs += [.style(domID(of: id), .flexDirection), .style(domID(of: id), .flexWrap)]
            }
            addStructureInputs(domID(of: id), into: &inputs)
        }
        var leaves: [LayoutDOMView] = []
        var hidden: [NodeID] = []
        collectInline(id, leaves: &leaves, hidden: &hidden)
        var boxed: Set<NodeID> = []
        var owners: Set<NodeID> = []
        for leaf in leaves {
            let owner: LayoutDOMView = leaf.inheritedStyleOwner
            if owners.insert(owner.id).inserted {
                inputs.append(.style(owner.id, .whiteSpace))
                inputs.append(contentsOf: fontInputs(for: owner.id, in: self.inputs))
            }
            if let el = leaf.element {
                // CSS 2.1 §9.6: an absolutely positioned box takes no room in the line, whatever its size.
                if !self.inputs.isAbsolute(el.id) { inputs.append(contentsOf: LayoutInputTable.embedSizeKeys(el.ref.id)) }
                inputs.append(.style(el.ref.id, .display))
                inputs.append(.style(el.ref.id, .float))
                inputs.append(.style(el.ref.id, .position))
                if el.tag == "button" {
                    for input in inputsInside(el.ref.id) { inputs.append(contentsOf: LayoutInputTable.embedSizeKeys(input)) }
                }
            }
            var ancestor: LayoutDOMView? = leaf.parent
            while let node = ancestor, node.style.computed.layout.display == .inline {
                if boxed.insert(node.id).inserted {
                    inputs.append(.style(node.id, .display))
                    inputs.append(.style(node.id, .float))
                    inputs.append(.style(node.id, .direction))
                    inputs.append(contentsOf: LayoutInputTable.boxEdgeKeys(node.id))
                    if owners.insert(node.id).inserted { inputs.append(contentsOf: fontInputs(for: node.id, in: self.inputs)) }
                }
                ancestor = node.parent
            }
        }
        let strut: NodeID = lineStyleOwner(of: id)
        if !leaves.isEmpty || !boxed.isEmpty, owners.insert(strut).inserted { inputs.append(contentsOf: fontInputs(for: strut, in: self.inputs)) }
        for node in hidden {
            inputs.append(.style(node, .display))
        }
        if holdsReplacedElement(id) { inputs += containingBoxKeys(of: id, along: [.width, .height]) }
        return inputs
    }

    private func inputsInside(_ button: NodeID) -> [NodeID] {
        var found: [NodeID] = []
        var pending: [NodeID] = inputs.allChildren(button)
        while let node: NodeID = pending.popLast() {
            if inputs.tag(node) == "input" { found.append(node) }
            pending.append(contentsOf: inputs.allChildren(node))
        }
        return found
    }

    private func inlineLeaves(_ id: LayoutID) -> [LayoutDOMView] {
        var leaves: [LayoutDOMView] = []
        var hidden: [NodeID] = []
        collectInline(id, leaves: &leaves, hidden: &hidden)
        return leaves
    }

    private func collectInline(
        _ id: LayoutID,
        leaves: inout [LayoutDOMView],
        hidden: inout [NodeID]
    ) {
        let extraNodes: [LayoutDOMView] = blockExtraNodes(id)
        if !extraNodes.isEmpty {
            for node in extraNodes { collectLeaves(node, isBox: true, leaves: &leaves, hidden: &hidden) }
            return
        }
        if !inputs.hasBlockChild(domID(of: id)) {
            collectLeaves(domView(id), isBox: false, leaves: &leaves, hidden: &hidden)
            return
        }
        for child in boxChildren(id) where !inputs.isInFlowBlock(child.id) {
            collectLeaves(child, isBox: true, leaves: &leaves, hidden: &hidden)
        }
    }

    func blockChildrenInputs(_ id: LayoutID) -> [FieldKey] {
        guard layoutMode(id) == .block else { return [] }
        var inputs: [FieldKey] = []
        addStructureInputs(domID(of: id), into: &inputs)
        return inputs
    }

    private func addStructureInputs(_ node: NodeID, into keys: inout [FieldKey]) {
        var pending: [NodeID] = inputs.allChildren(node).reversed()
        while let child: NodeID = pending.popLast() {
            keys.append(.style(child, .display))
            keys.append(.style(child, .position))
            keys.append(.style(child, .float))
            if inputs.isInlineContainer(child) {
                let inner: [NodeID] = inputs.allChildren(child)
                if inner.allSatisfy({ inputs.isInlineContainer($0) }) {
                    keys.append(contentsOf: LayoutInputTable.boxEdgeKeys(child))
                    keys.append(contentsOf: fontInputs(for: child, in: inputs))
                }
                pending.append(contentsOf: inner.reversed())
            }
        }
    }

    private func boxChildren(_ id: LayoutID) -> [LayoutDOMView] {
        return inputs.boxChildren(domID(of: id)).map({ domView($0) })
    }

    // MARK: - Line plan

    mutating private func inlineTextLinePlan(_ id: LayoutID) -> InlineLinePlan? {
        let availableWidth: CGFloat = width(id) + InlineLinePlan.rounding
        if let stored: InlineLinePlan = self[block: id].content.inlineLinePlan,
            stored.fits?.contains(availableWidth) == true
        {
            return stored
        }
        profiler.count("layout.inline.plan.computed")
        let items: [InlineItem] = self[block: id].content.inlineItems
        var plan: [[Int]] = []
        var current: [Int] = []
        var cursorX: CGFloat = 0
        var updated: [InlineItem] = items
        var measuredNewWord: Bool = false
        var widestKept: CGFloat = 0
        var narrowestBreak: CGFloat = .infinity
        let zoom: CGFloat = zoom(id)

        for index in updated.indices {
            switch updated[index] {
            case .lineBreak:
                current.append(index)
                plan.append(current)
                current = []
                cursorX = 0
            case .embed, .box, .boxEdge, .float, .absolute:
                return nil
            case .text(var text):
                if text.hasSoftHypen { return nil }
                let wordWidth: CGFloat
                if let cached: CGFloat = text.measuredWidth {
                    wordWidth = cached
                } else {
                    wordWidth = text.font.measure(text.display ?? text.word)
                    text.measuredWidth = wordWidth
                    updated[index] = .text(text)
                    measuredNewWord = true
                }
                let width: CGFloat = wordWidth + spaceWidth(after: text, zoom: zoom)
                if text.spacing.breaksBefore {
                    // CSS Text 3 §4.1.2: the space after the last word of a line takes no room.
                    let end: CGFloat = cursorX + unbreakableWidth(from: index, measured: wordWidth, in: updated, zoom: zoom)
                    if end > availableWidth {
                        narrowestBreak = min(narrowestBreak, end)
                        if !current.isEmpty { plan.append(current) }
                        current = []
                        cursorX = 0
                    } else {
                        widestKept = max(widestKept, end)
                    }
                }
                current.append(index)
                cursorX += width
            }
        }

        if measuredNewWord {
            self[block: id].content.inlineItems = updated
        }
        plan.append(current)
        return InlineLinePlan(lines: plan, fits: widestKept..<narrowestBreak)
    }

    mutating private func setHeightInputs(_ id: LayoutID) {
        let children: [LayoutID] = childrenIDs(of: id)
        let declared: [LayoutID] = self[block: id].changes.declaredHeightChildren
        let unchanged: Bool = children == declared
        if unchanged { return }
        self[block: id].changes.declaredHeightChildren = children
        markUsed(.height, at: id)
    }

    func blockHeightInputs(_ id: LayoutID) -> [FieldKey] {
        var inputs: [FieldKey] = [
            .layout(id, .children),
            .layout(id, .zoom),
            .style(domID(of: id), .height),
            .style(domID(of: id), .minHeight),
            .style(domID(of: id), .maxHeight),
            .style(domID(of: id), .boxSizing),
            .style(domID(of: id), .paddingTop),
            .style(domID(of: id), .paddingBottom),
            .style(domID(of: id), .borderWidth),
            .style(domID(of: id), .borderStyle),
            .style(domID(of: id), .overflow),
        ]
        if isOutOfFlow(id) {
            inputs += Self.absoluteHeightProperties.map({ .style(domID(of: id), $0) })
            inputs += containingBoxKeys(of: id, along: [.height])
        }
        // CSS 2.1 §9.5: lines are shortened beside the margin box of a float.
        if itemCell(id) != nil || isInlineBox(id) || blockFloating(id).side != .none {
            inputs += [.style(domID(of: id), .marginTop), .style(domID(of: id), .marginBottom)]
        }
        let itemProperties: [StyleProperty]
        if isGridContainer(id) {
            inputs += Self.gridContainerProperties.map({ .style(domID(of: id), $0) })
            itemProperties = Self.gridItemProperties
        } else if isFlexContainer(id) {
            inputs += Self.flexContainerProperties.map({ .style(domID(of: id), $0) })
            itemProperties = Self.flexItemProperties
        } else if isTableBox(id) {
            itemProperties = Self.tableProperties
            inputs += itemProperties.map({ .style(domID(of: id), $0) })
            for column: NodeID in tableColumnNodes(domID(of: id)) { inputs += [.style(column, .display), .style(column, .width)] }
        } else {
            itemProperties = []
        }
        for child in childrenIDs(of: id) {
            inputs += itemProperties.map({ .style(domID(of: child), $0) })
            inputs.append(.style(domID(of: child), .position))
            if isOutOfFlow(child) { continue }
            inputs.append(.layout(child, .height))
            inputs.append(.style(domID(of: child), .marginTop))
            inputs.append(.style(domID(of: child), .marginBottom))
            if isBlock(child) {
                inputs.append(.layout(child, .zoom))
                inputs.append(.style(domID(of: child), .paddingTop))
                inputs.append(.style(domID(of: child), .paddingBottom))
                inputs.append(.style(domID(of: child), .borderWidth))
                inputs.append(.style(domID(of: child), .borderStyle))
                inputs.append(.style(domID(of: child), .float))
                inputs.append(.style(domID(of: child), .clear))
                if blockFloating(child).clear != .none {
                    inputs.append(.layout(child, .y))
                    inputs.append(.layout(id, .y))
                }
            }
        }
        return inputs
    }

    mutating func blockMarkChildrenDirty(_ id: LayoutID) {
        self[block: id].changes.childChanges.removeAll()
        markField(.inlineContent, at: id)
        markField(.children, at: id)
    }

    mutating func blockNoteAppendedChildren(_ id: LayoutID, _ nodes: [NodeID]) {
        self[block: id].changes.childChanges.append(.append(nodes))
        markAncestorsDirty(from: id)
    }

    mutating func blockNoteInsertedChildren(_ id: LayoutID, _ nodes: [NodeID], before reference: NodeID) {
        self[block: id].changes.childChanges.append(.insert(nodes, before: reference))
        markAncestorsDirty(from: id)
    }

    mutating func setBlockPrevious(_ id: LayoutID, _ newValue: LayoutID?) {
        setPreviousField(newValue, of: id)
    }

    // CSS 2.1 §9.6: an absolutely positioned box is removed from the normal flow and has no
    // impact on later siblings, so a block is placed after the nearest earlier sibling that is
    // still in flow.
    func blockPrevious(_ id: LayoutID) -> LayoutID? {
        if let parent: LayoutID = parentID(of: id), placesOwnChildren(parent) { return nil }
        var previous: LayoutID? = previousID(of: id)
        while let candidate: LayoutID = previous, isOutOfFlow(candidate) {
            previous = previousID(of: candidate)
        }
        return previous
    }

    func isOutOfFlow(_ id: LayoutID) -> Bool {
        return isBlock(id) && domView(id).style.computed.layout.position.kind == .absolute
    }

    func blockLayoutNeeded(_ id: LayoutID) -> Bool {
        if hasDirtyDescendants(at: id) {
            profiler.count("layout.dirtyDescendants")
            return true
        }
        let state: FieldState = self[node: id].state.fields.state
        if state.isDirty(.zoom) || state.isDirty(.x) || state.isDirty(.y)
            || state.isDirty(.width) || state.isDirty(.height)
        {
            return true
        }
        return state.isDirty(.inlineContent)
            || state.isDirty(.children)
            || !self[block: id].changes.childChanges.isEmpty
    }

    mutating func layoutBlock(_ id: LayoutID) {
        var open: OpenBlocks = OpenBlocks()
        enterBlock(id, in: &open)
        layoutOpenBlocks(&open)
    }

    mutating func layoutAbsoluteBoxes(in container: LayoutID) {
        var open: OpenBlocks = OpenBlocks()
        openAbsoluteBoxes(in: container, &open)
        layoutOpenBlocks(&open)
    }

    private func openAbsoluteBoxes(in container: LayoutID, _ open: inout OpenBlocks) {
        let boxes: [LayoutID] = self[document: rootID].absolutes.boxes(in: container)
        guard !boxes.isEmpty else { return }
        open.absolutes.append(OpenAbsolutes(container: container, depth: open.depth, boxes: boxes))
    }

    mutating private func layoutOpenBlocks(_ open: inout OpenBlocks) {
        while !open.isEmpty {
            guard let child: LayoutID = nextChild(in: &open) else {
                if !open.blocks.isEmpty { leaveLastBlock(in: &open) }
                continue
            }
            if isBlock(child) {
                enterBlock(child, in: &open)
            } else {
                layout(child)
                if isLine(child) { open.blocks[open.blocks.count - 1].insertNext(inlineBoxes(in: child)) }
            }
        }
    }

    mutating private func nextChild(in open: inout OpenBlocks) -> LayoutID? {
        while open.lastIsPlacingAbsolutes {
            guard let step: AbsoluteStep = open.absolutes[open.absolutes.count - 1].popNext() else {
                finishAbsoluteBoxes(open.absolutes.removeLast())
                continue
            }
            switch step {
            case .place(let box): return box
            case .settle(let box): if movesAfterItsHeight(box) { return box }
            }
        }
        if open.lastIsPlacingLines {
            if let float: LayoutID = nextLineBlock(&open.lines[open.lines.count - 1]) { return float }
            leaveLines(in: &open)
        }
        guard !open.blocks.isEmpty else { return nil }
        guard open.lastIsContainer else { return nextFlowChild(&open.blocks[open.blocks.count - 1]) }
        return nextItem(&open.containers[open.containers.count - 1])
    }

    mutating private func nextItem(_ container: inout OpenContainer) -> LayoutID? {
        switch container {
        case .grid(var grid):
            defer { container = .grid(grid) }
            return nextGridItem(&grid)
        case .flex(var flex):
            defer { container = .flex(flex) }
            return nextFlexItem(&flex)
        case .table(var table):
            defer { container = .table(table) }
            return nextTableItem(&table)
        }
    }

    // CSS 2.1 §10.6.4: the height of the containing block comes first, so Saka lays an absolutely
    // positioned box out once its containing block is finished.
    mutating private func nextFlowChild(_ block: inout OpenBlock) -> LayoutID? {
        while let child: LayoutID = block.popNext() {
            guard isOutOfFlow(child) else { return child }
            noteAbsoluteBox(child)
        }
        return nil
    }

    mutating private func leaveLastBlock(in open: inout OpenBlocks) {
        let itemsHeight: CGFloat? = open.lastIsContainer ? contentHeight(of: open.containers.removeLast()) : nil
        let block: OpenBlock = open.blocks.removeLast()
        leaveBlock(block, itemsHeight: itemsHeight)
        openAbsoluteBoxes(in: block.id, &open)
    }

    private func contentHeight(of container: OpenContainer) -> CGFloat? {
        switch container {
        case .grid(let grid): return grid.contentHeight
        case .flex(let flex): return flex.contentHeight
        case .table(let table): return tableContentHeight(table)
        }
    }

    private func openContainer(_ id: LayoutID) -> OpenContainer? {
        guard placesOwnChildren(id) else { return nil }
        let outOfFlow: [LayoutID] = childrenIDs(of: id).filter({ !isItem($0) })
        if isTableBox(id) { return .table(OpenTable(id: id, root: tableRoot(of: id), outOfFlow: outOfFlow)) }
        return isFlexContainer(id) ? .flex(OpenFlex(id: id, outOfFlow: outOfFlow)) : .grid(OpenGrid(id: id, outOfFlow: outOfFlow))
    }

    private func pushBlock(_ id: LayoutID, in open: inout OpenBlocks) {
        let container: OpenContainer? = openContainer(id)
        open.blocks.append(OpenBlock(
            id: id,
            children: container == nil ? childrenIDs(of: id) : [],
            childrenSpan: profiler.begin("layout.visit.children")
        ))
        if let container: OpenContainer { open.containers.append(container) }
    }

    mutating private func enterBlock(_ id: LayoutID, in open: inout OpenBlocks) {
        guard blockLayoutNeeded(id) else {
            profiler.count("layout.skipped")
            return
        }
        profiler.count("layout.visited")
        resolveOwnSpacing(of: id)
        let style: BlockStyle = profiler.measure("layout.blockStyle", { blockStyle(id) })
        let visitSpan: ProfileSpan = profiler.begin("layout.visit")
        let work: BlockWork = prepareBlock(id, style: style)
        if case .lines(let floats) = work {
            enterLines(id, floats: floats, visitSpan: visitSpan, in: &open)
            return
        }
        profiler.end(visitSpan)
        if case .none = work {
            profiler.count("layout.inline.children.skipped")
            finishBlock(id, contentHeight: nil)
            settle(id)
            return
        }
        pushBlock(id, in: &open)
    }

    mutating private func leaveBlock(_ block: OpenBlock, itemsHeight: CGFloat?) {
        let id: LayoutID = block.id
        profiler.end(block.childrenSpan)
        setHeightInputs(id)
        finishBlock(id, contentHeight: itemsHeight ?? measuredFlowHeight(id))
        settle(id)
    }

    mutating func settle(_ id: LayoutID) {
        setDirtyDescendants(false, at: id)
        if let line: LayoutID = parentID(of: id), isLine(line) { setDirtyDescendants(false, at: line) }
    }

    private enum BlockWork {
        case children
        case lines(FloatExclusions)
        case none
    }

    mutating private func prepareBlock(_ id: LayoutID, style: BlockStyle) -> BlockWork {
        var work: BlockWork = .children
        let oldGeometry: GeometryFields = self[node: id].state.fields.geometry
        let widthWasDirty: Bool = isDirty(.width, at: id)
        let geometryDirty: Bool = isDirty(.zoom, at: id) || isDirty(.x, at: id)
            || isDirty(.y, at: id) || widthWasDirty || shrinksToFit(id, style: style) || isPositionedByFloats(id)
        do {
            profiler.count("layout.rebuilt")
            if geometryDirty {
                let geometrySpan: ProfileSpan = profiler.begin("layout.visit.geometry")
                placeBlockFrame(id, style: style)
                profiler.end(geometrySpan)
            }
            resolveSpacing(inside: id)
            let frameMoved: Bool = geometryDirty
                && (x(id) != oldGeometry.origin.x || y(id) != oldGeometry.origin.y)
            let widthChanged: Bool = geometryDirty && widthWasDirty
            let resized: Bool = geometryDirty && width(id) != oldGeometry.size.width
            if frameMoved {
                for child in childrenIDs(of: id) where isLine(child) {
                    markField(.y, at: child)
                }
            }

            let modeSpan: ProfileSpan = profiler.begin("layout.mode")
            let mode: LayoutMode = layoutMode(id)
            profiler.end(modeSpan)
            if mode == .block {
                profiler.count("layout.mode.block")
                let reformats: Bool = changesFormatting(id)
                if isDirty(.children, at: id) || reformats {
                    setChildrenField(rebuildBlockChildren(id), of: id)
                } else if !self[block: id].changes.childChanges.isEmpty {
                    let changes: [BlockChildChange] = self[block: id].changes.childChanges
                    self[block: id].changes.childChanges.removeAll()
                    if !placesOwnChildren(id), let changed: [LayoutID] = applyBlockChanges(id, changes) {
                        countChildChanges(changes)
                        setChildrenField(changed, of: id)
                    } else {
                        setChildrenField(rebuildBlockChildren(id), of: id)
                    }
                }

                if isDirty(.inlineContent, at: id) {
                    let revision: UInt64 = storedInlineContent(id) + 1
                    setInlineContentClean(revision, for: id)
                    if !placesOwnChildren(id) { releaseItemCells(of: id) }
                    if reformats { markStaticPlaces(of: id) }
                    self[block: id].content.inlineObjects.removeAll(keepingCapacity: true)
                    self[block: id].content.inlineLinePlan = nil
                }
            } else {
                profiler.count("layout.mode.inline")
                let hasChildChanges: Bool = !self[block: id].changes.childChanges.isEmpty
                let inlineContentChanged: Bool = isDirty(.inlineContent, at: id) || hasChildChanges
                if hasChildChanges {
                    self[block: id].changes.childChanges.removeAll()
                }
                _ = zoom(id)

                var preservedItems: Bool = false
                if inlineContentChanged {
                    let preserveObjects: Bool = canRefreshFontsOnly(id)
                    let refreshSpan: ProfileSpan = profiler.begin("layout.inline.refresh")
                    preservedItems = refreshInlineItems(id, preservingObjects: preserveObjects)
                    profiler.end(refreshSpan)
                }
                let floats: FloatExclusions = floatExclusions(for: id)
                let ownBoxChanged: Bool = hasChangedInlineBox(id)
                let hasOwnFloats: Bool = self[block: id].content.inlineItems.contains(where: { $0.isOutOfFlow })
                let floatsChanged: Bool = noteWrapped(id, hasOwnFloats ? floatContext(for: id) : floats.boxes)
                let oldPlan: InlineLinePlan? = self[block: id].content.inlineLinePlan
                let planSpan: ProfileSpan = profiler.begin("layout.inline.plan")
                let plan: InlineLinePlan? = floats.isEmpty ? inlineTextLinePlan(id) : nil
                profiler.end(planSpan)
                let shouldPlace: Bool
                if !floats.isEmpty || hasOwnFloats {
                    let ownFloatsDirty: Bool = hasOwnFloats && childrenIDs(of: id).contains(where: { child in
                        isBlock(child) && !isOutOfFlow(child) && blockLayoutNeeded(child)
                    })
                    shouldPlace = inlineContentChanged || floatsChanged || frameMoved || resized
                        || ownFloatsDirty || ownBoxChanged
                } else {
                    shouldPlace = inlineContentChanged
                        || floatsChanged
                        || plan == nil
                        || plan?.lines != oldPlan?.lines
                }
                let canReusePlan: Bool = !inlineContentChanged || preservedItems
                if !shouldPlace, widthChanged, !frameMoved, floats.isEmpty, !hasOwnFloats,
                    !isDirty(.height, at: id),
                    canSkipInlineChildren(id)
                {
                    updateInlineLineFrames(id)
                    work = .none
                }
                if shouldPlace {
                    if canReusePlan, let plan, let oldPlan {
                        let placeSpan: ProfileSpan = profiler.begin("layout.inline.place")
                        placeInlineItems(
                            id,
                            plan: plan.lines,
                            oldPlan: oldPlan.lines,
                            refreshMetrics: preservedItems
                        )
                        profiler.end(placeSpan)
                    } else {
                        work = .lines(floats)
                    }
                } else {
                    setChildrenField(childrenIDs(of: id), of: id)
                }
                if self[block: id].content.inlineLinePlan != plan {
                    self[block: id].content.inlineLinePlan = plan
                }
            }
        }
        return work
    }

    mutating private func measuredFlowHeight(_ id: LayoutID) -> CGFloat {
        let heightSpan: ProfileSpan = profiler.begin("layout.height")
        let height: CGFloat = flowHeight(of: childrenIDs(of: id), in: id)
        profiler.end(heightSpan)
        return isInlineBox(id) ? inlineBoxHeight(id, content: height) : height
    }

    mutating private func finishBlock(_ id: LayoutID, contentHeight: CGFloat?) {
        if let sumHeight = contentHeight {
            if self[block: id].sizing.contentHeight != sumHeight {
                self[block: id].sizing.contentHeight = sumHeight
            }
            setField(.height, definiteHeight(id) ?? heightLimits(id, zoom: zoom(id)).clamp(sumHeight), for: id)
        }

        if let el = domView(id).element, el.attributes["id"] == "toc" {
            setField(.height, height(id) + VSTEP, for: id)
        }

        recordFloatBox(id)
        recordInk(id)
    }

    func specifiedHeight(_ id: LayoutID) -> CGFloat? {
        return specifiedHeight(id, zoom: zoom(id))
    }

    // CSS 2.1 §10.5: a percentage is of the height of the containing block. Saka knows that height
    // for absolutely positioned boxes only, and takes auto for the others.
    func specifiedHeight(_ id: LayoutID, zoom: CGFloat) -> CGFloat? {
        guard !isAnonymousBox(id) else { return nil }
        let size: BoxStyle.Size = domView(id).style.computed.box.size
        guard let height: Length = size.height, height.percent == 0 || isOutOfFlow(id), !isTableBox(id) else { return nil }
        let available: CGFloat = height.percent == 0 ? 0 : containingBox(of: id).height
        return size.boxSizing.contentSize(
            specified: max(0, height.resolved(available: available, zoom: zoom)),
            paddingAndBorder: edgesInside(id, zoom: zoom).vertical
        )
    }

    func heightLimits(_ id: LayoutID, zoom: CGFloat) -> SizeLimits {
        guard !hasExtraNodes(id), !holdsReplacedElement(id) else { return .none }
        let size: BoxStyle.Size = domView(id).style.computed.box.size
        guard size.constraints.minimum.height != nil || size.constraints.maximum.height != nil else { return .none }
        let available: CGFloat? = isOutOfFlow(id) ? containingBox(of: id).height : nil
        return size.heightLimits(in: SizeSpace(available: available, zoom: zoom, edges: edgesInside(id, zoom: zoom).vertical))
    }

    func edgesInside(_ id: LayoutID, zoom: CGFloat) -> EdgeInsets {
        guard !hasExtraNodes(id), !holdsReplacedElement(id) else { return .zero }
        return domView(id).style.computed.box.paddingAndBorder.scaled(by: zoom)
    }

    private func countWidthChange(from old: GeometryFields, widthWasUsed: Bool, at id: LayoutID) {
        let new: GeometryFields = self[node: id].state.fields.geometry
        if !widthWasUsed || old.size.width != new.size.width {
            profiler.count("layout.width.changed")
        } else if old.origin.x != new.origin.x {
            profiler.count("layout.width.same.xMoved")
        } else if old.origin.y != new.origin.y {
            profiler.count("layout.width.same.yMoved")
        } else {
            profiler.count("layout.width.same.unmoved")
        }
    }

    mutating func usedBlockWidth(_ id: LayoutID, style: BlockStyle, zoom zoomValue: CGFloat) -> CGFloat {
        let containing: CGFloat = width(blockAround(id)!)
        guard !hasExtraNodes(id) else { return containing }
        if isTableBox(id) { return usedTableWidth(id, style: style, zoom: zoomValue) }
        let space: SizeSpace = widthSpace(style, border: borderValues(id), containing: containing, zoom: zoomValue)
        let limits: SizeLimits = style.box.size.widthLimits(in: space)
        if let written: CGFloat = style.box.size.content(style.box.size.width, in: space) { return limits.clamp(written) }
        let available: CGFloat = max(0, containing - blockOutsideWidth(id, style: style, zoom: zoomValue))
        guard shrinksToFit(id, style: style) else { return limits.clamp(available) }
        // CSS 2.1 §10.3.5: an auto-width float shrinks to fit its content.
        let container: CGFloat = holdsReplacedElement(id) ? containing : available
        let preferred: IntrinsicWidths = intrinsicWidths(of: domView(id), zoom: zoomValue, available: container)
        return limits.clamp(min(max(preferred.minContent, available), preferred.maxContent))
    }

    func widthSpace(_ style: BlockStyle, border: EdgeInsets, containing: CGFloat, zoom: CGFloat) -> SizeSpace {
        return SizeSpace(available: containing, zoom: zoom, edges: (style.box.padding.horizontal + border.horizontal) * zoom)
    }

    private func shrinksToFit(_ id: LayoutID, style: BlockStyle) -> Bool {
        if isTableBox(id) { return true }
        guard style.box.size.width == nil else { return false }
        if isOutOfFlow(id) || blockFloating(id).side != .none || isInlineBox(id) { return true }
        // CSS 2.1 §10.3.4: a block-level replaced element with auto margins keeps its own width.
        return holdsReplacedElement(id) && style.box.autoMargins.horizontal != .none
    }

    func usedAutoMargin(_ id: LayoutID, _ side: AutoMargins) -> CGFloat {
        guard let box: LayoutID = blockBox(of: id), let parent: LayoutID = parentID(of: box), isBlock(parent) else { return 0 }
        if isOutOfFlow(box) { return usedAbsoluteMargin(box, side) }
        guard side == .left || side == .right, itemCell(box) == nil, blockFloating(box).side == .none else { return 0 }
        let spacing: BoxStyle.Spacing = domView(box).style.computed.box.spacing
        let own: Rect = selfRect(id)
        let free: CGFloat = max(0, width(parent) - (own.right - own.left) - spacing.margin.scaled(by: zoom(box)).horizontal)
        let start: CGFloat = spacing.autoMargins.horizontal.startShare(of: free)
        return side == .left ? start : free - start
    }

    func blockOutsideWidth(_ id: LayoutID, style: BlockStyle, zoom zoomValue: CGFloat) -> CGFloat {
        guard !hasExtraNodes(id) else { return 0 }
        let ownBorder: EdgeInsets = borderValues(id).scaled(by: zoomValue)
        let margin: CGFloat = style.box.margin.left + style.box.margin.right
        let padding: CGFloat = style.box.padding.left + style.box.padding.right
        return (margin + padding) * zoomValue + ownBorder.horizontal
    }

    mutating private func placeBlockFrame(_ id: LayoutID, style: BlockStyle) {
        let zoomValue: CGFloat = resolvedZoom(id)
        if let cell: ItemCell = itemCell(id) {
            notePositioned(id, false)
            commitBlockFrame(itemFrame(id, style: style, cell: cell, zoom: zoomValue), for: id)
            return
        }
        if isOutOfFlow(id) {
            notePositioned(id, false)
            commitBlockFrame(absoluteFrame(id, style: style), for: id)
            return
        }
        if isInlineBox(id) {
            notePositioned(id, false)
            commitBlockFrame(inlineBoxFrame(id, style: style, zoom: zoomValue), for: id)
            return
        }
        let parent: LayoutID = parentID(of: id)!

        let floating: LayoutStyle.Floating = blockFloating(id)
        let anchor: Point? = floating.side != .none ? self[document: rootID].floats.anchors[id] : nil
        let parentX: CGFloat = x(parent)
        let ownBorder: EdgeInsets = borderValues(id).scaled(by: zoomValue)
        let padLeft: CGFloat = !hasExtraNodes(id)
            ? style.box.padding.left * zoomValue
            : 0
        let marginLeft: CGFloat = !hasExtraNodes(id) ? style.box.margin.left * zoomValue : 0
        let marginRight: CGFloat = !hasExtraNodes(id) ? style.box.margin.right * zoomValue : 0
        var frameX: CGFloat = parentX + marginLeft + padLeft + ownBorder.left

        let padHorizontal: CGFloat = !hasExtraNodes(id)
            ? (style.box.padding.left + style.box.padding.right) * zoomValue
            : 0
        let usedWidth: CGFloat = usedBlockWidth(id, style: style, zoom: zoomValue)
        var frameWidth: CGFloat = usedWidth

        if floating.side == .none, !hasExtraNodes(id) {
            let free: CGFloat = width(parent) - blockOutsideWidth(id, style: style, zoom: zoomValue) - usedWidth
            frameX += style.box.autoMargins.horizontal.startShare(of: max(0, free))
        }

        var besideFloats: Bool = false
        let ownTop: CGFloat = style.box.margin.top * zoomValue
        let padTop: CGFloat = style.box.padding.top * zoomValue
        let flowTop: CGFloat = blockPrevious(id).map({ flowBottom(of: $0, zoom: zoomValue) }) ?? y(parent)
        var frameY: CGFloat = flowTop + ownTop + ownBorder.top + padTop
        if floating.side != .none {
            let marginBoxWidth: CGFloat = marginLeft + ownBorder.horizontal + padHorizontal
                + frameWidth + marginRight
            let origin: Point = anchor ?? floatPlacer(for: id, top: flowTop).origin(
                side: floating.side,
                width: marginBoxWidth,
                top: flowTop,
                clear: floating.clear
            )
            frameX = origin.x + marginLeft + ownBorder.left + padLeft
            frameY = origin.y + ownTop + ownBorder.top + padTop
        } else if floating.clear != .none,
            let bottom: CGFloat = floatBottom(before: id, clearing: floating.clear)
        {
            // CSS 2.1 §9.5.2: clearance puts the top border edge below the
            // bottom outer edge of the cleared floats.
            frameY = max(frameY, bottom + ownBorder.top + padTop)
        }
        if floating.side == .none, !hasExtraNodes(id), establishesFormattingContext(id) {
            // CSS 2.1 §9.5: the border box of a block that starts its own formatting context
            // must not overlap the margin box of earlier floats: it sits beside them when it
            // fits, below them when it does not.
            let marginTop: CGFloat = frameY - ownTop - ownBorder.top - padTop
            let placer: FloatPlacer = floatPlacer(for: id, top: marginTop)
            if !placer.earlier.isEmpty {
                besideFloats = true
                let outside: CGFloat = marginLeft + ownBorder.horizontal + padHorizontal + marginRight
                let isAutoWidth: Bool = style.box.size.width == nil && !holdsReplacedElement(id)
                let space: SizeSpace = widthSpace(style, border: borderValues(id), containing: width(parent), zoom: zoomValue)
                let limits: SizeLimits = style.box.size.widthLimits(in: space)
                let needed: CGFloat = isAutoWidth
                    ? limits.clamp(intrinsicWidths(of: domView(id), zoom: zoomValue, available: frameWidth).minContent)
                    : frameWidth
                let room: FloatRoom = placer.room(top: marginTop, width: needed + outside)
                frameY += room.top - marginTop
                frameX = room.left + marginLeft + ownBorder.left + padLeft
                if isAutoWidth {
                    let free: CGFloat = max(0, room.right - room.left - outside)
                    frameWidth = isTableBox(id) ? max(needed, min(frameWidth, free)) : limits.clamp(free)
                }
                frameX += style.box.autoMargins.horizontal.startShare(of: max(0, room.right - room.left - outside - frameWidth))
            }
        }
        let readsFloats: Bool = floating.side != .none ? anchor == nil : floating.clear != .none || besideFloats
        notePositioned(id, readsFloats)

        if domView(id).element?.attributes["id"] == "toc" {
            frameY += VSTEP
        }

        commitBlockFrame((zoom: zoomValue, x: frameX, y: frameY, width: frameWidth), for: id)
    }

    func flowBottom(of previous: LayoutID, zoom: CGFloat) -> CGFloat {
        let bottom: CGFloat = y(previous) + height(previous)
        guard isBlock(previous) else { return bottom }
        let margin: CGFloat = hasExtraNodes(previous) ? 0 : domView(previous).style.computed.box.spacing.margin.bottom
        return bottom + padding(previous, .paddingBottom) + borderWidths(previous).bottom + margin * zoom
    }

    private mutating func commitBlockFrame(
        _ frame: (zoom: CGFloat, x: CGFloat, y: CGFloat, width: CGFloat),
        for id: LayoutID
    ) {
        let oldGeometry: GeometryFields = self[node: id].state.fields.geometry
        let widthWasUsed: Bool = isUsed(.width, at: id)
        setFrame(frame, for: id)
        countWidthChange(from: oldGeometry, widthWasUsed: widthWasUsed, at: id)
    }

    mutating private func flowHeight(of children: [LayoutID], in parent: LayoutID) -> CGFloat {
        var total: CGFloat = 0
        for childID in children {
            // CSS 2.1 §10.6.3: out-of-flow children add nothing to the parent's height,
            // but the in-flow children after them still do.
            if isOutOfFlow(childID) { continue }
            var h: CGFloat = height(childID)
            if isBlock(childID) {
                let floating: LayoutStyle.Floating = blockFloating(childID)
                if floating.side != .none { continue }
                let childStyle: BlockStyle = blockStyle(childID)
                let childZoom: CGFloat = zoom(childID)
                if isPositionedByFloats(childID) {
                    let marginTop: CGFloat = y(childID) - childStyle.box.padding.top * childZoom
                        - borderWidths(childID).top - childStyle.box.margin.top * childZoom
                    total = max(total, marginTop - y(parent))
                }
                h += (childStyle.box.padding.top + childStyle.box.padding.bottom) * childZoom
                h += borderWidths(childID).vertical
                h += (childStyle.box.margin.top + childStyle.box.margin.bottom) * childZoom
            } else if isLine(childID) {
                h += self[line: childID].placement.floatInsets.gap
            }
            total += h
        }
        return total
    }

    private enum LayoutMode {
        case block
        case inline
    }

    private func layoutMode(_ id: LayoutID) -> LayoutMode {
        if hasExtraNodes(id) { return .inline }
        let node: NodeID = domID(of: id)
        let inputs: LayoutInputs = inputs
        if inputs.text(node) != nil { return .inline }
        if inputs.hasBlockChild(node) || inputs.placesOwnChildren(node) { return .block }
        guard let tag: String = inputs.tag(node) else { return .inline }
        let replaced: Bool = tag != "button" && LayoutInputs.replacedTags.contains(tag)
        return inputs.children(node).isEmpty && !replaced ? .block : .inline
    }

    private func canSkipInlineChildren(_ id: LayoutID) -> Bool {
        guard leftShare(ofLinesIn: id) == 0 else {
            return false
        }
        let items: [InlineItem] = self[block: id].content.inlineItems
        guard items.allSatisfy({ item in
            if case .text = item { return true }
            return false
        }) else {
            return false
        }
        let children: [LayoutID] = childrenIDs(of: id)
        return !children.isEmpty && children.allSatisfy({ isLine($0) })
    }

    private mutating func updateInlineLineFrames(_ id: LayoutID) {
        let frameX: CGFloat = x(id)
        let frameWidth: CGFloat = width(id)
        let frameZoom: CGFloat = zoom(id)
        for line in childrenIDs(of: id) where isLine(line) {
            setFrame(
                (zoom: frameZoom, x: frameX, y: y(line), width: frameWidth),
                for: line
            )
        }
    }

    mutating private func rebuildBlockChildren(_ id: LayoutID) -> [LayoutID] {
        profiler.count("layout.children.rebuilt")
        self[block: id].changes.childChanges.removeAll()
        var state: BlockChildBuild = BlockChildBuild()
        var pool: BlockPool = reusableChildren(of: id)
        consumeBlockChildren(id, boxChildren(id), state: &state, pool: &pool)
        finishBlockChildren(id, &state, pool: &pool)
        restartReorderedFloats(from: childrenIDs(of: id), to: state.built, in: id)
        return state.built
    }

    mutating private func appendBlockChildren(
        _ id: LayoutID,
        _ nodes: [LayoutDOMView],
        to current: [LayoutID]
    ) -> [LayoutID]? {
        guard !hasExtraNodes(id),
            current.allSatisfy({ isBlock($0) })
        else {
            return nil
        }
        if let lastID: LayoutID = current.last {
            if !hasExtraNodes(lastID), domView(lastID).element?.tag == "h6" {
                return nil
            }
        }
        guard let first: LayoutDOMView = firstVisibleChild(in: nodes) else {
            return nil
        }

        var state: BlockChildBuild = BlockChildBuild(
            built: current,
            previous: lastFlowChild(id, in: current)
        )
        if inputs.canJoinRun(first.id), let lastID: LayoutID = state.built.last {
            let extras: [LayoutDOMView] = blockExtraNodes(lastID)
            if !extras.isEmpty, extras.allSatisfy({ inputs.canJoinRun($0.id) }) {
                state.built.removeLast()
                state.inlineRun = extras
                state.previous = previousID(of: lastID)
            }
        }

        var pool: BlockPool = BlockPool([:])
        consumeBlockChildren(id, nodes, state: &state, pool: &pool)
        finishBlockChildren(id, &state, pool: &pool)
        return state.built
    }

    mutating private func applyBlockChanges(
        _ id: LayoutID,
        _ changes: [BlockChildChange]
    ) -> [LayoutID]? {
        var current: [LayoutID] = childrenIDs(of: id)
        for change in changes {
            switch change {
            case .append(let nodes):
                let views: [LayoutDOMView] = nodes.flatMap({ inputs.expanded($0) }).map({ domView($0) })
                guard let next: [LayoutID] = appendBlockChildren(id, views, to: current) else {
                    return nil
                }
                current = next
            case .insert(let nodes, let reference):
                let views: [LayoutDOMView] = nodes.flatMap({ inputs.expanded($0) }).map({ domView($0) })
                guard let next: [LayoutID] = insertBlockChildren(
                    id,
                    views,
                    before: domView(reference),
                    in: current
                ) else {
                    return nil
                }
                current = next
            }
        }
        return current
    }

    private func countChildChanges(_ changes: [BlockChildChange]) {
        for change in changes {
            switch change {
            case .append(_):
                profiler.count("layout.children.appended")
            case .insert(_, _):
                profiler.count("layout.children.inserted")
            }
        }
    }

    mutating private func insertBlockChildren(
        _ id: LayoutID,
        _ nodes: [LayoutDOMView],
        before reference: LayoutDOMView,
        in current: [LayoutID]
    ) -> [LayoutID]? {
        guard !hasExtraNodes(id),
            current.allSatisfy({ isBlock($0) })
        else {
            return nil
        }
        guard let index: Int = blockChildIndex(of: reference, in: current) else {
            return nil
        }
        guard !nodes.contains(where: { $0.element?.tag == "h6" }) else {
            return nil
        }
        if index > 0, isRunIn(current[index - 1]) {
            return nil
        }
        if isRunIn(current[index]) {
            return nil
        }
        guard let first: LayoutDOMView = firstVisibleChild(in: nodes) else {
            return current
        }

        if inputs.canJoinRun(first.id), index > 0, hasExtraNodes(current[index - 1]) {
            return nil
        }
        if inputs.isOutOfFlow(reference.id), nodes.contains(where: { !$0.style.computed.layout.display.isBlockLevel }) {
            return nil
        }

        let prefix: [LayoutID] = Array(current[..<index])
        var state: BlockChildBuild = BlockChildBuild(
            built: prefix,
            previous: lastFlowChild(id, in: prefix)
        )
        var pool: BlockPool = BlockPool([:])
        consumeBlockChildren(id, nodes, state: &state, pool: &pool)
        finishBlockChildren(id, &state, pool: &pool)

        var previous: LayoutID? = state.previous
        for id in current[index...] {
            setBlockPrevious(id, previous)
            let isFlow: Bool = hasExtraNodes(id) || !isOutOfFlow(domView(id))
            if isFlow { previous = id }
        }

        var result: [LayoutID] = state.built
        result.append(contentsOf: current[index...])
        return result
    }

    private func blockChildIndex(
        of reference: LayoutDOMView,
        in current: [LayoutID]
    ) -> Int? {
        for (index, id) in current.enumerated() {
            let extras: [LayoutDOMView] = blockExtraNodes(id)
            if domID(of: id) == reference.id, extras.isEmpty {
                return index
            }
            if extras.contains(where: { $0.id == reference.id }) {
                return nil
            }
        }
        return nil
    }

    private func isRunIn(_ id: LayoutID) -> Bool {
        let first: LayoutDOMView = blockExtraNodes(id).first ?? domView(id)
        return first.element?.tag == "h6"
    }

    private func firstVisibleChild(in nodes: [LayoutDOMView]) -> LayoutDOMView? {
        return nodes.first(where: { $0.style.computed.layout.display != .none })
    }

    private func lastFlowChild(_ id: LayoutID, in children: [LayoutID]) -> LayoutID? {
        for id in children.reversed() {
            if isBlock(id), hasExtraNodes(id) {
                return id
            }
            if !isOutOfFlow(domView(id)) {
                return id
            }
        }
        return nil
    }

    mutating private func consumeBlockChildren(
        _ id: LayoutID,
        _ nodes: [LayoutDOMView],
        state: inout BlockChildBuild,
        pool: inout BlockPool
    ) {
        for child in nodes {
            if child.style.computed.layout.display == .none {
                continue
            }
            let joinsRun: Bool = inputs.isOutOfFlow(child.id) && !state.inlineRun.isEmpty && !placesOwnChildren(id)
            let isBlock: Bool = child.style.computed.layout.display.isBlockLevel && !joinsRun
            if isBlock {
                if let el = child.element, el.tag == "h6", !placesOwnChildren(id) {
                    flushInlineRun(id, &state, pool: &pool)
                    state.pendingRunIn = el
                } else {
                    flushInlineRun(id, &state, pool: &pool)
                    if let runIn: LayoutElementView = state.pendingRunIn {
                        let run: [NodeID] = [runIn.ref.id, child.id]
                        let next: LayoutID = takeBlock(run[0], extraNodes: run, from: &pool, previous: state.previous)
                            ?? makeAnonymousBlock(extraNodes: run, parent: id, previous: state.previous)
                        state.built.append(next)
                        state.previous = next
                        state.pendingRunIn = nil
                    } else {
                        let next: LayoutID = takeBlock(child.id, extraNodes: [], from: &pool, previous: state.previous)
                            ?? makeBlock(dom: child.id, parent: id, previous: state.previous)
                        self[document: rootID].floats.anchors[next] = nil
                        state.built.append(next)
                        if !isOutOfFlow(child) {
                            state.previous = next
                        }
                    }
                }
            } else {
                state.inlineRun.append(child)
            }
        }
    }

    mutating private func flushInlineRun(
        _ id: LayoutID,
        _ state: inout BlockChildBuild,
        pool: inout BlockPool
    ) {
        guard !state.inlineRun.isEmpty else { return }
        if placesOwnChildren(id), isBlankRun(state.inlineRun) {
            state.inlineRun = []
            return
        }
        let run: [NodeID] = state.inlineRun.map({ $0.id })
        let anon: LayoutID = takeBlock(run[0], extraNodes: run, from: &pool, previous: state.previous)
            ?? makeAnonymousBlock(extraNodes: run, parent: id, previous: state.previous)
        state.built.append(anon)
        state.previous = anon
        state.inlineRun = []
    }

    mutating private func finishBlockChildren(
        _ id: LayoutID,
        _ state: inout BlockChildBuild,
        pool: inout BlockPool
    ) {
        flushInlineRun(id, &state, pool: &pool)
        if let runIn: LayoutElementView = state.pendingRunIn {
            let next: LayoutID = takeBlock(runIn.ref.id, extraNodes: [], from: &pool, previous: state.previous)
                ?? makeBlock(dom: runIn.ref.id, parent: id, previous: state.previous)
            state.built.append(next)
        }
    }

    private func reusableChildren(of id: LayoutID) -> BlockPool {
        var blocks: [NodeID: LayoutID] = [:]
        for child in childrenIDs(of: id) where isBlock(child) {
            blocks[domID(of: child)] = child
        }
        return BlockPool(blocks)
    }

    mutating private func takeBlock(
        _ dom: NodeID,
        extraNodes: [NodeID],
        from pool: inout BlockPool,
        previous: LayoutID?
    ) -> LayoutID? {
        guard let old: LayoutID = pool.take(dom),
            self[block: old].content.extraNodes == extraNodes
        else { return nil }
        profiler.count("layout.children.kept")
        if extraNodes.isEmpty {
            setPrimary(old, for: dom)
        } else {
            markField(.inlineContent, at: old)
        }
        setBlockPrevious(old, previous)
        return old
    }

    // MARK: - Padding

    private func paddingValue(_ id: LayoutID, _ side: StyleProperty) -> CGFloat {
        let insets: EdgeInsets = domView(id).style.computed.box.spacing.padding
        switch side {
        case .paddingTop: return insets.top
        case .paddingRight: return insets.right
        case .paddingBottom: return insets.bottom
        case .paddingLeft: return insets.left
        default: return 0
        }
    }

    func padding(_ id: LayoutID, _ side: StyleProperty) -> CGFloat {
        guard !hasExtraNodes(id), !holdsReplacedElement(id) else { return 0 }
        return max(0, paddingValue(id, side) * zoom(id))
    }

    func paddingVertical(_ id: LayoutID) -> CGFloat {
        return padding(id, .paddingTop) + padding(id, .paddingBottom)
    }

    func boxHeight(_ id: LayoutID) -> CGFloat {
        return height(id) + paddingVertical(id) + borderWidths(id).vertical + (itemCell(id)?.inset ?? 0)
    }

    // MARK: - Border

    func borderValues(_ id: LayoutID) -> EdgeInsets {
        guard !hasExtraNodes(id), !holdsReplacedElement(id) else { return .zero }
        return domView(id).style.computed.box.decoration.border.usedWidths
    }

    func blockBorderWidths(_ id: LayoutID) -> EdgeInsets {
        return borderValues(id).scaled(by: zoom(id))
    }

    // MARK: - Inline items

    mutating private func enterLines(
        _ id: LayoutID,
        floats: FloatExclusions,
        visitSpan: ProfileSpan,
        in open: inout OpenBlocks
    ) {
        let placeSpan: ProfileSpan = profiler.begin("layout.inline.place")
        let placement: InlinePlacement = startInlinePlacement(id, floats: floats)
        let spans: LineSpans = LineSpans(
            visit: visitSpan,
            place: placeSpan,
            items: profiler.begin("layout.inline.place.items")
        )
        open.lines.append(OpenLines(depth: open.blocks.count, spans: spans, placement: placement))
    }

    /// CSS 2.1 §9.5.1 rule 6: a float in inline content goes no higher than the
    /// top of the line it appears on. It stays on that line when it fits
    /// beside what the line already holds, and goes below the line otherwise.
    mutating private func nextLineBlock(_ lines: inout OpenLines) -> LayoutID? {
        let id: LayoutID = lines.placement.parent
        let items: [InlineItem] = self[block: id].content.inlineItems
        if let index: Int = lines.last, let block: LayoutID = resolve(lines.placement.object(at: index)) {
            if case .box = items[index] {
                placeInlineBox(block, of: id, at: index, into: &lines.placement)
            } else {
                wrapLines(of: id, around: block, in: &lines.placement)
            }
        }
        while let index: Int = lines.popIndex(below: items.count) {
            if case .float(let element) = items[index] {
                return positionInlineFloat(id, element, index: index, in: &lines.placement)
            }
            if case .box(let element, _) = items[index] {
                return startInlineBox(id, element, index: index, in: &lines.placement)
            }
            placeInlineItem(id, items[index], index: index, into: &lines.placement)
        }
        return nil
    }

    mutating private func leaveLines(in open: inout OpenBlocks) {
        var lines: OpenLines = open.lines.removeLast()
        let id: LayoutID = lines.placement.parent
        profiler.end(lines.spans.items)
        finishInlinePlacement(id, self[block: id].content.inlineItems, &lines.placement)
        profiler.end(lines.spans.place)
        profiler.end(lines.spans.visit)
        pushBlock(id, in: &open)
    }

    mutating private func startInlinePlacement(_ id: LayoutID, floats: FloatExclusions) -> InlinePlacement {
        let content: BlockContent = self[block: id].content
        if textRuns[id] == nil {
            textRuns[id] = TextRun(items: content.inlineItems)
        }
        let reusable: [LayoutID] = childrenIDs(of: id).filter({ isLine($0) })
        var placement: InlinePlacement = InlinePlacement(
            parent: id,
            reusableLines: reusable,
            objects: content.inlineObjects
        )
        placement.wrap(around: floats, from: y(id))
        placement.stand(on: strut(of: id))
        profiler.measure("layout.inline.place.setup", {
            placement.start(in: &self)
        })
        return placement
    }

    mutating private func placeInlineItem(
        _ id: LayoutID,
        _ item: InlineItem,
        index: Int,
        into placement: inout InlinePlacement
    ) {
        switch item {
        case .lineBreak(let node):
            placement.growStrut(breakExtent(node, in: placement, isAlone: placement.lineIsEmpty))
            placement.openWaitingBoxes(in: &self)
            placement.endLine(in: &self)
        case .text(let text):
            placeText(id, text, index: index, into: &placement)
        case .embed(let element, _):
            placeEmbed(id, element, index: index, into: &placement)
        case .boxEdge(let edge):
            placeBoxEdge(id, edge, into: &placement)
        case .absolute(let element):
            anchorAbsoluteBox(id, element, index: index, in: &placement)
        case .float, .box:
            break
        }
    }

    mutating private func finishInlinePlacement(
        _ id: LayoutID,
        _ items: [InlineItem],
        _ placement: inout InlinePlacement
    ) {
        profiler.measure("layout.inline.place.finish", {
            placement.finish(in: &self)
        })
        if placement.objectsChanged {
            self[block: id].content.inlineObjects = placement.objects
        }
        var boxes: [LayoutID] = []
        for (index, item) in items.enumerated() where item.isOutOfFlow {
            if let box: LayoutID = resolve(placement.object(at: index)) { boxes.append(box) }
        }
        profiler.measure("layout.inline.place.parentChildren", {
            setInlineChildrenField(placement.lines + boxes, of: id)
        })
        profiler.count("layout.lines.total", by: placement.lines.count)
    }

    mutating private func outOfFlowBlock(
        _ id: LayoutID,
        _ element: LayoutElementView,
        index: Int,
        in placement: inout InlinePlacement
    ) -> LayoutID {
        if let cached: LayoutID = resolve(placement.object(at: index)), contains(cached), isBlock(cached),
            !hasExtraNodes(cached), domID(of: cached) == element.id, parentID(of: cached) == id
        {
            return cached
        }
        let block: LayoutID = makeBlock(dom: element.id, parent: id, previous: nil)
        placement.setObject(handle(block), at: index)
        return block
    }

    // CSS 2.1 §10.3.7 and §10.6.4: the static position is where the box would have been with
    // "position: static". Saka ends the line before a box that was block-level.
    mutating private func anchorAbsoluteBox(
        _ id: LayoutID,
        _ element: LayoutElementView,
        index: Int,
        in placement: inout InlinePlacement
    ) {
        let box: LayoutID = outOfFlowBlock(id, element, index: index, in: &placement)
        let origin: Point
        if inputs.style(element.id).layout.position.wasInline {
            origin = Point(x: x(id) + placement.lineLeft + placement.cursorX, y: placement.lineTop)
        } else {
            origin = Point(x: x(id), y: placement.lineIsEmpty ? placement.lineTop : placement.lineBottom)
        }
        self[document: rootID].floats.anchors[box] = origin
        markField(.x, at: box)
        markField(.y, at: box)
    }

    mutating private func positionInlineFloat(
        _ id: LayoutID,
        _ element: LayoutElementView,
        index: Int,
        in placement: inout InlinePlacement
    ) -> LayoutID {
        let float: LayoutID = outOfFlowBlock(id, element, index: index, in: &placement)
        let style: BlockStyle = blockStyle(float)
        let floatZoom: CGFloat = resolvedZoom(float)
        let marginBoxWidth: CGFloat = usedBlockWidth(float, style: style, zoom: floatZoom)
            + blockOutsideWidth(float, style: style, zoom: floatZoom)
        let blockWidth: CGFloat = width(id)
        let fitsOnLine: Bool = placement.lineIsEmpty
            || placement.cursorX + marginBoxWidth <= placement.lineWidth(blockWidth)
        let top: CGFloat = fitsOnLine ? placement.lineTop : placement.lineBottom
        var own: [FloatBox] = []
        for (itemIndex, handle) in placement.objects where itemIndex < index {
            guard let object: LayoutID = resolve(handle), parentID(of: object) == id else { continue }
            if let box: FloatBox = self[document: rootID].floats.boxes[object] {
                own.append(box)
            }
        }
        let floating: LayoutStyle.Floating = blockFloating(float)
        let origin: Point = floatPlacer(inside: id, top: top, own: own).origin(
            side: floating.side,
            width: marginBoxWidth,
            top: top,
            clear: floating.clear
        )
        self[document: rootID].floats.anchors[float] = origin
        markField(.x, at: float)
        markField(.y, at: float)
        markField(.width, at: float)
        return float
    }

    private func wrapLines(of id: LayoutID, around float: LayoutID, in placement: inout InlinePlacement) {
        let blockWidth: CGFloat = width(id)
        guard let box: FloatBox = self[document: rootID].floats.boxes[float] else { return }
        let base: FloatExclusions = placement.floats.isEmpty
            ? FloatExclusions(boxes: [], left: x(id), right: x(id) + blockWidth, strut: lineExtent(of: lineStyleOwner(of: id), zoom: zoom(id)).height)
            : placement.floats
        placement.avoid(base.adding(box))
    }

    mutating private func refreshReusedLine(
        _ line: LayoutID,
        items: [InlineItem]
    ) {
        let children: [LayoutID] = childrenIDs(of: line)
        guard self[line: line].content.inlineWidths.count == children.count else { return }
        var widths: [CGFloat] = self[line: line].content.inlineWidths
        var spaces: [CGFloat] = self[line: line].content.spaces
        let zoom: CGFloat = zoom(parentID(of: line)!)
        for (index, child) in children.enumerated() where isText(child) {
            let textFragment: TextFragment? = self[text: child].fragment
            guard let fragment: TextFragment = textFragment,
                fragment.start >= 0,
                fragment.start + fragment.count <= items.count
            else { continue }
            var width: CGFloat = 0
            for itemIndex in fragment.start..<(fragment.start + fragment.count) {
                guard case .text(let item) = items[itemIndex] else { continue }
                let measured: CGFloat = item.measuredWidth
                    ?? item.font.measure(item.display ?? item.word)
                spaces[index] = spaceWidth(after: item, zoom: zoom)
                width += measured + spaces[index]
                self[text: child].metrics.extent = item.run.lineFont.extent
            }
            widths[index] = width
            self[text: child].metrics.width = width
            self[text: child].metrics.measured = true
            markField(.font, at: child)
            markField(.width, at: child)
        }
        self[line: line].content.inlineWidths = widths
        self[line: line].content.spaces = spaces
    }

    mutating private func placeInlineItems(
        _ id: LayoutID,
        plan: [[Int]],
        oldPlan: [[Int]],
        refreshMetrics: Bool
    ) {
        let data: BlockData = self[block: id]
        let items: [InlineItem] = data.content.inlineItems
        if textRuns[id] == nil {
            textRuns[id] = TextRun(items: items)
        }
        let oldLines: [LayoutID] = childrenIDs(of: id).filter({ isLine($0) })
        var oldLineByStart: [Int: (line: LayoutID, count: Int)] = [:]
        for index in oldPlan.indices where index < oldLines.count {
            guard let start: Int = oldPlan[index].first else { continue }
            oldLineByStart[start] = (oldLines[index], oldPlan[index].count)
        }
        var reusable: [Int: LayoutID] = [:]
        var used: Set<LayoutID> = []
        for index in plan.indices {
            guard let start: Int = plan[index].first,
                let old: (line: LayoutID, count: Int) = oldLineByStart[start],
                old.count == plan[index].count,
                childrenIDs(of: old.line).contains(where: { isText($0) }),
                !used.contains(old.line)
            else { continue }
            reusable[index] = old.line
            used.insert(old.line)
        }
        var free: LinePool = LinePool(oldLines.filter({ !used.contains($0) }))
        let collectsBoxes: Bool = !items.contains(where: { item in
            if case .embed = item { return true }
            return false
        })
        var placement: InlinePlacement = InlinePlacement(
            parent: id,
            reusableLines: [],
            objects: data.content.inlineObjects,
            collectsBoxes: collectsBoxes
        )
        placement.stand(on: strut(of: id))
        var lines: [LayoutID] = []
        var previous: LayoutID? = nil
        let zoom: CGFloat = zoom(id)
        for (index, range) in plan.enumerated() {
            if let line: LayoutID = reusable[index] {
                if refreshMetrics {
                    refreshReusedLine(line, items: items)
                    setStrut(placement.strut.union(strut(for: range, items, in: placement)), of: line)
                }
                let previousChanged: Bool = reuseLine(line, previous: previous)
                setLineChildrenField(
                    childrenIDs(of: line),
                    of: line,
                    previousChanged: previousChanged
                )
                lines.append(line)
                previous = line
                profiler.count("layout.inline.place.reusedLines")
                continue
            }
            let line: LayoutID
            if let freeLine: LayoutID = free.take() {
                line = freeLine
            } else {
                line = makeLine(dom: domID(of: id), parent: id, previous: previous)
            }
            placement.start(at: line, previous: previous, in: &self)
            placement.growStrut(strut(for: range, items, in: placement))
            for itemIndex in range {
                guard case .text(let text) = items[itemIndex] else { continue }
                let measured: CGFloat = text.measuredWidth ?? text.font.measure(text.display ?? text.word)
                let advance: InlineAdvance = InlineAdvance(width: measured, space: spaceWidth(after: text, zoom: zoom))
                placement.appendText(text, advance, index: itemIndex, in: &self)
            }
            placement.finish(in: &self)
            lines.append(line)
            previous = line
            profiler.count("layout.inline.place.rebuiltLines")
        }
        if placement.objectsChanged {
            self[block: id].content.inlineObjects = placement.objects
        }
        setInlineChildrenField(lines, of: id)
        profiler.count("layout.lines.total", by: lines.count)
    }

    private func strut(for range: [Int], _ items: [InlineItem], in placement: InlinePlacement) -> InlineExtent {
        var strut: InlineExtent = .none
        for index in range {
            switch items[index] {
            case .lineBreak(let node): strut = strut.union(breakExtent(node, in: placement, isAlone: range.count == 1))
            case .text where index != range[0]: strut = strut.union(spaceExtent(before: index, in: placement))
            default: continue
            }
        }
        return strut
    }

    private static let inlineFontProperties: StylePropertySet = [
        .fontSize, .fontFamily, .fontWeight, .fontStyle, .lineHeight,
    ]

    private func canRefreshFontsOnly(_ id: LayoutID) -> Bool {
        guard !isDirty(.children, at: id),
            self[block: id].changes.childChanges.isEmpty
        else { return false }
        guard inputs.styleChanges(domID(of: id)).isDisjoint(with: LayoutInputTable.structuralStyleProperties) else { return false }
        for leaf in inlineLeaves(id) {
            let owner: LayoutDOMView = leaf.inheritedStyleOwner
            guard inputs.styleChanges(owner.id).isDisjoint(with: LayoutInputTable.structuralStyleProperties) else { return false }
            if leaf.text != nil, isInsideAbbr(leaf.ref) {
                return false
            }
        }

        var fontChanged: Bool = isDirty(.zoom, at: id)
        for leaf in inlineLeaves(id) {
            let owner: LayoutDOMView = leaf.inheritedStyleOwner
            let changes: StylePropertySet = inputs.styleChanges(owner.id)
            if !changes.isDisjoint(with: Self.inlineFontProperties) {
                fontChanged = true
            }
        }
        return fontChanged
    }

    private func canScaleMeasuredWidths(_ id: LayoutID) -> Bool {
        let disallowed: StylePropertySet = [.fontFamily, .fontWeight, .fontStyle]
        for leaf in inlineLeaves(id) {
            let owner: LayoutDOMView = leaf.inheritedStyleOwner
            guard inputs.styleChanges(owner.id).isDisjoint(with: disallowed) else { return false }
        }
        return true
    }

    @discardableResult
    mutating private func refreshInlineItems(_ id: LayoutID, preservingObjects: Bool) -> Bool {
        var data: BlockData = self[block: id]
        if preservingObjects, !data.content.inlineItems.isEmpty {
            let scaleWidths: Bool = canScaleMeasuredWidths(id)
            var items: [InlineItem] = data.content.inlineItems
            var fonts: [NodeID: LineFont] = [:]
            var scales: [NodeID: CGFloat] = [:]
            for index in items.indices {
                guard case .text(let item) = items[index] else { continue }
                let node: NodeID = item.run.node
                let font: LineFont
                if let cached: LineFont = fonts[node] {
                    font = cached
                } else {
                    font = lineFont(of: node, in: id)
                    fonts[node] = font
                }
                let scale: CGFloat?
                if scaleWidths {
                    if let cached: CGFloat = scales[node] {
                        scale = cached
                    } else if item.run.font.size == 0 {
                        scale = nil
                    } else {
                        let next: CGFloat = font.font.size / item.run.font.size
                        scales[node] = next
                        scale = next
                    }
                } else {
                    scale = nil
                }
                items[index] = .text(item.withFont(font, measuredWidthScale: scale))
            }
            data.content.inlineItems = items
            if textRuns[id] == nil {
                textRuns[id] = TextRun(items: items)
            }
            profiler.count("layout.inline.items.reused", by: items.count)
        } else {
            var items: [InlineItem] = []
            collectItems(id, into: &items)
            data.content.inlineItems = items
            textRuns[id] = TextRun(items: items)
            if !preservingObjects {
                data.content.inlineObjects.removeAll(keepingCapacity: true)
            }
            profiler.count("layout.inline.items.rebuilt", by: items.count)
        }
        if !preservingObjects || data.content.inlineItems.isEmpty {
            data.content.inlineLinePlan = nil
        } else {
            data.content.inlineLinePlan?.fits = nil
        }
        let reusablePlan: Bool = preservingObjects && !data.content.inlineItems.isEmpty
        self[block: id] = data
        let revision: UInt64 = storedInlineContent(id) + 1
        setInlineContent(revision, for: id)
        return reusablePlan
    }

    private func collectLeaves(
        _ root: LayoutDOMView,
        isBox: Bool,
        leaves: inout [LayoutDOMView],
        hidden: inout [NodeID]
    ) {
        var pending: [LayoutDOMView] = [root]
        while let node: LayoutDOMView = pending.popLast() {
            if node.id != root.id, inputs.isDisplayNone(node.id) {
                hidden.append(node.id)
                continue
            }
            let isOutOfFlow: Bool = (isBox || node.id != root.id) && inputs.isOutOfFlow(node.id)
            if isOutOfFlow || node.text != nil {
                leaves.append(node)
                continue
            }
            guard let el = node.element else { continue }
            if el.tag == "br" || isEmbed(el) || (isBox || node.id != root.id) && inputs.isInlineBox(el.id) {
                leaves.append(node)
                continue
            }
            for child in inputs.allChildren(node.id).reversed() { pending.append(domView(child)) }
        }
    }

    private func collectItems(_ id: LayoutID, into items: inout [InlineItem]) {
        let extraNodes: [LayoutDOMView] = blockExtraNodes(id)
        if !extraNodes.isEmpty {
            appendRunItems(id, extraNodes, into: &items)
            return
        }
        if !inputs.hasBlockChild(domID(of: id)) {
            appendItems(id, domView(id), boxed: false, into: &items)
            return
        }
        for child in boxChildren(id) where !inputs.isInFlowBlock(child.id) {
            appendItems(id, child, boxed: true, into: &items)
        }
    }

    // CSS 2.1 §9.2.1.1: the text before and after the block sits in anonymous blocks, and each
    // part still belongs to the broken inline element.
    private func appendRunItems(_ id: LayoutID, _ run: [LayoutDOMView], into items: inout [InlineItem]) {
        let container: NodeID = domID(of: parentID(of: id)!)
        var found: [InlineItem] = []
        var hasContent: Bool = false
        var open: [NodeID] = []
        var last: NodeID = run[0].id
        for node in run {
            let owners: [NodeID] = brokenOwners(of: node.id, in: container)
            let shared: Int = zip(open, owners).prefix(while: { $0 == $1 }).count
            closeOwners(open[shared...], after: last, into: &found)
            for owner in owners[shared...] where hasInlineBoxEdges(owner) {
                let isCut: Bool = inputs.boxChildren(owner).first != node.id
                found.append(.boxEdge(InlineBoxEdge(dom: owner, side: .start, isCut: isCut)))
            }
            let count: Int = found.count
            appendItems(id, node, boxed: true, into: &found)
            hasContent = hasContent || found.count > count
            open = owners
            last = node.id
        }
        closeOwners(open[...], after: last, into: &found)
        if hasContent { items.append(contentsOf: found) }
    }

    private func closeOwners(_ owners: ArraySlice<NodeID>, after last: NodeID, into items: inout [InlineItem]) {
        for owner in owners.reversed() where hasInlineBoxEdges(owner) {
            let isCut: Bool = inputs.boxChildren(owner).last != last
            items.append(.boxEdge(InlineBoxEdge(dom: owner, side: .end, isCut: isCut)))
        }
    }

    private func brokenOwners(of node: NodeID, in container: NodeID) -> [NodeID] {
        var owners: [NodeID] = []
        var current: NodeID? = inputs.parent(node)
        while let owner: NodeID = current, owner != container {
            owners.append(owner)
            current = inputs.parent(owner)
        }
        return owners.reversed()
    }

    private func appendItems(
        _ id: LayoutID,
        _ root: LayoutDOMView,
        boxed: Bool,
        into items: inout [InlineItem]
    ) {
        var pending: [InlineStep] = [.enter(root)]
        while let step: InlineStep = pending.popLast() {
            switch step {
            case .leave(let dom):
                items.append(.boxEdge(InlineBoxEdge(dom: dom, side: .end, isCut: false)))
            case .enter(let node):
                let isBoxed: Bool = boxed || node.id != root.id
                if isBoxed, let el = node.element, inputs.isFloat(el.id) {
                    items.append(.float(el))
                    continue
                }
                if isBoxed, let el = node.element, inputs.isAbsolute(el.id) {
                    items.append(.absolute(el))
                    continue
                }
                if isBoxed, let el = node.element, inputs.isInlineBox(el.id) {
                    items.append(.box(el, InlineSpacing(
                        space: .none,
                        breaksBefore: canBreak(after: items, beforeEmbed: true, wraps: wraps(around: el.id))
                    )))
                    continue
                }
                guard let el = node.element, el.tag != "br", !isEmbed(el) else {
                    addItems(id, for: node, into: &items)
                    continue
                }
                if el.tag == "wbr" { noteBreak(in: &items) }
                if isBoxed, hasInlineBoxEdges(el.id) {
                    items.append(.boxEdge(InlineBoxEdge(dom: el.id, side: .start, isCut: false)))
                    pending.append(.leave(el.id))
                }
                for child in node.children.reversed() { pending.append(.enter(child)) }
            }
        }
    }

    private func hasInlineBoxEdges(_ node: NodeID) -> Bool {
        let style: ComputedStyle = inputs.style(node)
        guard style.layout.display == .inline else { return false }
        return style.box.hasInlineEdges
    }

    /// CSS 2.1 §8.6: an element's start edge is its left one in
    /// left-to-right text and its right one in right-to-left text. Breaking
    /// lines only needs how much room each line gives up; the line decides
    /// which side of the fragment it goes on.
    mutating private func placeBoxEdge(
        _ id: LayoutID,
        _ edge: InlineBoxEdge,
        into placement: inout InlinePlacement
    ) {
        let width: CGFloat = boxEdgeWidth(edge, zoom: zoom(id))
        switch edge.side {
        case .start: placement.openBox(edge, width: width, in: &self)
        case .end:
            placement.closeBox(edge, width: width, in: &self)
            if placement.opensOnThisLine(edge.dom) { placement.growStrut(edgeExtent(edge.dom, in: id)) }
        }
    }

    func boxEdgeWidth(_ edge: InlineBoxEdge, zoom: CGFloat) -> CGFloat {
        let style: ComputedStyle = inputs.style(edge.dom)
        let edges: EdgeInsets = edge.isCut ? .zero : style.box.outerEdges.scaled(by: zoom)
        let isLeft: Bool = (edge.side == .start) != (style.text.direction == .rtl)
        return isLeft ? edges.left : edges.right
    }

    private func isEmbed(_ el: LayoutElementView) -> Bool {
        return LayoutInputs.replacedTags.contains(el.tag)
    }

    private func addItems(_ id: LayoutID, for leaf: LayoutDOMView, into items: inout [InlineItem]) {
        if let text = leaf.text {
            addTextNode(id, text, into: &items)
        } else if let el = leaf.element {
            if el.tag == "br" {
                items.append(.lineBreak(el.id))
            } else {
                items.append(.embed(el, InlineSpacing(
                    space: .none,
                    breaksBefore: canBreak(after: items, beforeEmbed: true, wraps: wraps(around: el.id))
                )))
            }
        }
    }

    private func addTextNode(
        _ id: LayoutID,
        _ textNode: LayoutTextView,
        into items: inout [InlineItem]
    ) {
        let owner: NodeID = inputs.inheritedStyleOwner(textNode.ref.id)
        let mode: WhiteSpaceMode = inputs.style(owner).text.whiteSpace
        let run: InlineTextRun = InlineTextRun(
            node: textNode.ref.id,
            lineFont: lineFont(of: textNode.ref.id, in: id),
            whiteSpace: mode,
            isAbbr: isInsideAbbr(textNode.ref),
        )
        if mode.keepsNewlines {
            let segments: [String] = textNode.text.components(separatedBy: "\n")
            for (i, segment) in segments.enumerated() {
                if i > 0 { items.append(.lineBreak(textNode.ref.id)) }
                addSegment(id, text: segment, run: run, into: &items)
            }
        } else {
            addSegment(id, text: textNode.text, run: run, into: &items)
        }
    }

    private func addSegment(
        _ id: LayoutID,
        text: String,
        run: InlineTextRun,
        into items: inout [InlineItem]
    ) {
        if run.whiteSpace.keepSpaces {
            for piece: Substring in run.whiteSpace.pieces(of: text) { addWord(id, String(piece), run: run, into: &items) }
        } else {
            if text.first?.separatesWords == true { noteSpace(before: run, in: &items) }
            for word in text.split(whereSeparator: { $0.separatesWords }) {
                noteSpace(betweenWordsOf: run, in: &items)
                addWord(id, String(word), run: run, into: &items)
            }
            if text.last?.separatesWords == true { noteSpace(betweenWordsOf: run, in: &items) }
        }
    }

    private func addWord(
        _ id: LayoutID,
        _ word: String,
        run: InlineTextRun,
        into items: inout [InlineItem]
    ) {
        profiler.count("text.words")

        if run.isAbbr && word.contains(where: { $0.isLowercase }) {
            addAbbrWord(id, run: run, word: word, into: &items)
            return
        }
        items.append(.text(InlineTextItem(
            run: run,
            payload: TextPayload(word: word, display: nil, fontOverride: nil),
            spacing: InlineSpacing(space: .none, breaksBefore: canBreak(after: items, beforeEmbed: false, wraps: run.whiteSpace.wraps))
        )))
    }

    mutating private func placeEmbed(
        _ id: LayoutID,
        _ element: LayoutElementView,
        index: Int,
        into placement: inout InlinePlacement
    ) {
        placement.flushText(in: &self)
        switch element.tag {
        case "input": addInput(id, element, index: index, into: &placement)
        case "button": addButton(id, element, index: index, into: &placement)
        case "img": addImage(id, element, index: index, into: &placement)
        case "iframe": addIframe(id, element, index: index, into: &placement)
        case "canvas": addCanvas(id, element, index: index, into: &placement)
        default: break
        }
    }

    mutating private func placeText(
        _ id: LayoutID,
        _ item: InlineTextItem,
        index: Int?,
        into placement: inout InlinePlacement
    ) {
        let font: BrowserFont = item.font
        let measured: CGFloat = item.measuredWidth ?? font.measure(item.display ?? item.word)
        let zoom: CGFloat = zoom(id)
        let advance: InlineAdvance = InlineAdvance(width: measured, space: spaceWidth(after: item, zoom: zoom))
        let wraps: Bool = item.spacing.breaksBefore
        let needed: CGFloat = wraps && index != nil
            ? unbreakableWidth(from: index!, measured: widthInLine(of: item, measured: measured), in: self[block: id].content.inlineItems, zoom: zoom)
            : measured
        let extent: InlineExtent = item.run.lineFont.extent
        if wraps {
            placement.dropBelowFloats(toFit: needed, extent: extent, blockWidth: width(id))
        }
        let brokeEarly: Bool = {
            if !placement.fits(needed, extent: extent, blockWidth: width(id)) && (wraps || item.hasSoftHypen) {
                if item.hasSoftHypen, item.run.whiteSpace.wraps {
                    let parts: [String] = item.word.components(separatedBy: "\u{00AD}")
                    var chunk: String = ""
                    var breakIdx: Int = -1
                    for (i, part) in parts.dropLast().enumerated() {
                        let candidate: String = chunk + part + "-"
                        if placement.fits(font.measure(candidate), extent: extent, blockWidth: width(id)) {
                            chunk = chunk + part
                            breakIdx = i
                        }
                    }
                    if breakIdx >= 0 {
                        placement.flushText(in: &self)
                        placement.grow(extent)
                        appendToLine(id, clone(item, word: chunk + "-", spacing: .none), index: nil, into: &placement)
                        placement.endLine(in: &self)
                        placeText(
                            id,
                            clone(item, word: parts[(breakIdx + 1)...].joined(separator: "\u{00AD}"), spacing: InlineSpacing(space: item.spacing.space, breaksBefore: true)),
                            index: nil,
                            into: &placement
                        )
                        return true
                    }
                }
                if wraps, !placement.lineIsEmpty { placement.endLine(in: &self) }
                placement.dropBelowFloats(toFit: needed, extent: extent, blockWidth: width(id))
            }
            return false
        }()
        if brokeEarly { return }

        var measuredItem: InlineTextItem = item
        if measuredItem.measuredWidth == nil {
            measuredItem.measuredWidth = measured
        }
        placement.grow(extent)
        if let index, !placement.lineIsEmpty { placement.growStrut(spaceExtent(before: index, in: placement)) }
        placement.appendText(measuredItem, advance, index: index ?? 0, in: &self)
        placement.cursorX += advance.total
    }

    mutating private func appendToLine(
        _ id: LayoutID,
        _ item: InlineTextItem,
        index: Int?,
        into placement: inout InlinePlacement
    ) {
        let font: BrowserFont = item.font
        guard let lineID: LayoutID = placement.currentLine else { return }
        let previous: LayoutID? = placement.children.last
        let text: LayoutID
        if let index,
            let object: LayoutID = resolve(placement.object(at: index)),
            let cached: LayoutID = cachedText(object, node: item.run.node, word: item.word)
        {
            text = cached
            profiler.count("layout.inline.text.cached")
            setFontAndPrevious(
                font,
                previous: previous,
                measuredWidth: item.measuredWidth,
                for: text
            )
        } else {
            profiler.count("layout.inline.text.new")
            text = makeText(
                TextData(
                    payload: TextPayload(
                        word: item.word,
                        display: item.display,
                        fontOverride: item.fontOverride
                    ),
                    fragment: nil,
                    metrics: TextMetrics(
                        width: item.measuredWidth ?? 0,
                        whiteSpace: item.run.whiteSpace,
                        measured: item.measuredWidth != nil
                    )
                ),
                dom: item.run.node,
                parent: lineID,
                previous: previous
            )
            setFontAndPrevious(
                font,
                previous: previous,
                measuredWidth: item.measuredWidth,
                for: text
            )
            if let index {
                placement.setObject(handle(text), at: index)
            }
        }
        setTextExtent(item.run.lineFont.extent, for: text)
        let measured: CGFloat = item.measuredWidth ?? font.measure(item.display ?? item.word)
        placement.append(text, InlineAdvance(width: measured, space: spaceWidth(after: item, zoom: zoom(id))))
    }

    private func clone(_ item: InlineTextItem, word: String, spacing: InlineSpacing) -> InlineTextItem {
        return InlineTextItem(
            run: item.run,
            payload: TextPayload(word: word, display: nil, fontOverride: item.fontOverride),
            spacing: spacing
        )
    }

    mutating private func addInput(
        _ id: LayoutID,
        _ node: LayoutElementView,
        index: Int,
        into placement: inout InlinePlacement
    ) {
        if node.attributes["type"] == "hidden" { return }

        let zoom: CGFloat = zoom(id)
        let w: CGFloat = embedLineWidth(node, available: containingSize(inside: id), zoom: zoom)
        makeRoom(for: LinePiece(index: index, width: w, extent: embedExtent(node, in: id)), of: id, in: &placement)
        guard let lineID: LayoutID = placement.currentLine else { return }
        let previous: LayoutID? = placement.children.last
        let input: LayoutID
        if let object: LayoutID = resolve(placement.object(at: index)),
            let cached: LayoutID = cachedEmbed(object, .input, node: node)
        {
            input = cached
            attachEmbed(cached, to: lineID, previous: previous)
        } else {
            input = makeEmbed(dom: node.ref.id, data: .input, parent: lineID, previous: previous)
            placement.setObject(handle(input), at: index)
        }
        let advance: InlineAdvance = InlineAdvance(width: w, space: spaceAfterEmbed(id, at: index))
        placement.append(input, advance)
        placement.cursorX += advance.total
    }

    mutating private func addButton(
        _ id: LayoutID,
        _ node: LayoutElementView,
        index: Int,
        into placement: inout InlinePlacement
    ) {
        let zoom: CGFloat = zoom(id)
        let w: CGFloat = embedLineWidth(node, available: containingSize(inside: id), zoom: zoom)
        makeRoom(for: LinePiece(index: index, width: w, extent: embedExtent(node, in: id)), of: id, in: &placement)
        guard let lineID: LayoutID = placement.currentLine else { return }
        let previous: LayoutID? = placement.children.last
        let button: LayoutID
        if let object: LayoutID = resolve(placement.object(at: index)),
            let cached: LayoutID = cachedEmbed(object, .button, node: node)
        {
            button = cached
            attachEmbed(cached, to: lineID, previous: previous)
        } else {
            button = makeEmbed(
                dom: node.ref.id,
                data: .button(ButtonData(cursorX: 0)),
                parent: lineID,
                previous: previous
            )
            placement.setObject(handle(button), at: index)
        }
        let advance: InlineAdvance = InlineAdvance(width: w, space: spaceAfterEmbed(id, at: index))
        placement.append(button, advance)
        placement.cursorX += advance.total
    }

    mutating private func addImage(
        _ id: LayoutID,
        _ node: LayoutElementView,
        index: Int,
        into placement: inout InlinePlacement
    ) {
        let zoom: CGFloat = zoom(id)
        let w: CGFloat = embedLineWidth(node, available: containingSize(inside: id), zoom: zoom)
        makeRoom(for: LinePiece(index: index, width: w, extent: embedExtent(node, in: id)), of: id, in: &placement)
        guard let lineID: LayoutID = placement.currentLine else { return }
        let previous: LayoutID? = placement.children.last
        let image: LayoutID
        if let object: LayoutID = resolve(placement.object(at: index)),
            let cached: LayoutID = cachedEmbed(object, .image, node: node)
        {
            image = cached
            attachEmbed(cached, to: lineID, previous: previous)
        } else {
            image = makeEmbed(
                dom: node.ref.id,
                data: .image(ImageData(imageHeight: 0)),
                parent: lineID,
                previous: previous
            )
            placement.setObject(handle(image), at: index)
        }
        let advance: InlineAdvance = InlineAdvance(width: w, space: spaceAfterEmbed(id, at: index))
        placement.append(image, advance)
        placement.cursorX += advance.total
    }

    mutating private func addIframe(
        _ id: LayoutID,
        _ node: LayoutElementView,
        index: Int,
        into placement: inout InlinePlacement
    ) {
        let zoom: CGFloat = zoom(id)
        let w: CGFloat = embedLineWidth(node, available: containingSize(inside: id), zoom: zoom)
        makeRoom(for: LinePiece(index: index, width: w, extent: embedExtent(node, in: id)), of: id, in: &placement)
        guard let lineID: LayoutID = placement.currentLine else { return }
        let previous: LayoutID? = placement.children.last
        let iframe: LayoutID
        if let object: LayoutID = resolve(placement.object(at: index)),
            let cached: LayoutID = cachedEmbed(object, .iframe, node: node)
        {
            iframe = cached
            attachEmbed(cached, to: lineID, previous: previous)
        } else {
            iframe = makeEmbed(
                dom: node.ref.id,
                data: .iframe,
                parent: lineID,
                previous: previous
            )
            placement.setObject(handle(iframe), at: index)
        }
        let advance: InlineAdvance = InlineAdvance(width: w, space: spaceAfterEmbed(id, at: index))
        placement.append(iframe, advance)
        placement.cursorX += advance.total
    }

    mutating private func addCanvas(
        _ id: LayoutID,
        _ node: LayoutElementView,
        index: Int,
        into placement: inout InlinePlacement
    ) {
        let zoom: CGFloat = zoom(id)
        let w: CGFloat = embedLineWidth(node, available: containingSize(inside: id), zoom: zoom)
        makeRoom(for: LinePiece(index: index, width: w, extent: embedExtent(node, in: id)), of: id, in: &placement)
        guard let lineID: LayoutID = placement.currentLine else { return }
        let previous: LayoutID? = placement.children.last
        let canvas: LayoutID
        if let object: LayoutID = resolve(placement.object(at: index)),
            let cached: LayoutID = cachedEmbed(object, .canvas, node: node)
        {
            canvas = cached
            attachEmbed(cached, to: lineID, previous: previous)
        } else {
            canvas = makeEmbed(
                dom: node.ref.id,
                data: .canvas,
                parent: lineID,
                previous: previous
            )
            placement.setObject(handle(canvas), at: index)
        }
        let advance: InlineAdvance = InlineAdvance(width: w, space: spaceAfterEmbed(id, at: index))
        placement.append(canvas, advance)
        placement.cursorX += advance.total
    }

    mutating func makeRoom(for piece: LinePiece, of id: LayoutID, in placement: inout InlinePlacement) {
        let items: [InlineItem] = self[block: id].content.inlineItems
        switch items[piece.index] {
        case .embed(let element, let spacing), .box(let element, let spacing):
            let around: InlineExtent = piece.extent.isNone ? .none : inlineExtent(around: element.id, in: id)
            if spacing.breaksBefore {
                let needed: CGFloat = unbreakableWidth(from: piece.index, measured: piece.width, in: items, zoom: zoom(id))
                placement.makeRoom(for: needed, extent: piece.extent.union(around), blockWidth: width(id), in: &self)
            } else {
                placement.grow(piece.extent)
            }
            placement.growStrut(around)
            if !piece.extent.isNone, !placement.lineIsEmpty { placement.growStrut(spaceExtent(before: piece.index, in: placement)) }
        case .text, .float, .absolute, .boxEdge, .lineBreak: break
        }
    }

    func spaceAfterEmbed(_ id: LayoutID, at index: Int) -> CGFloat {
        return spaceWidth(after: self[block: id].content.inlineItems[index], zoom: zoom(id))
    }

    private func isInsideAbbr(_ node: LayoutDOMView) -> Bool {
        var current: LayoutDOMView? = node.parent
        while let c = current {
            if let el = c.element, el.tag == "abbr" { return true }
            current = c.parent
        }
        return false
    }

    private func addAbbrWord(
        _ id: LayoutID,
        run: InlineTextRun,
        word: String,
        into items: inout [InlineItem]
    ) {
        var runs: [(String, Bool)] = []
        for ch in word {
            let isLower: Bool = ch.isLowercase
            if runs.last?.1 == isLower {
                runs[runs.count - 1].0.append(ch)
            } else {
                runs.append((String(ch), isLower))
            }
        }

        let fontSpec: TextStyle.Font = inputs.style(inputs.inheritedStyleOwner(run.node)).text.font
        let weight: String = fontSpec.weight.cssValue
        let styleStr: String = fontSpec.style.browserFontStyle
        let sizeInt: Int = Int(fontSpec.size)
        let smallSize: Int = Int(Double(sizeInt))
        let family: String = fontSpec.family

        for (text, isLower) in runs {
            let displayText: String = isLower ? text.uppercased() : text
            let font: BrowserFont =
                isLower
                ? getFont(size: smallSize, weight: "bold", style: styleStr, family: family)
                : getFont(size: sizeInt, weight: weight, style: styleStr, family: family)
            items.append(.text(InlineTextItem(
                run: run,
                payload: TextPayload(word: text, display: displayText, fontOverride: font),
                spacing: InlineSpacing(space: .none, breaksBefore: canBreak(after: items, beforeEmbed: false, wraps: run.whiteSpace.wraps))
            )))
        }
    }

    private func cachedText(
        _ id: LayoutID,
        node: NodeID,
        word: String
    ) -> LayoutID? {
        guard contains(id) else { return nil }
        guard isText(id),
            domID(of: id) == node,
            self[text: id].payload.word == word
        else { return nil }
        return id
    }

    private func cachedEmbed(
        _ id: LayoutID,
        _ kind: EmbedMatch,
        node: LayoutElementView
    ) -> LayoutID? {
        guard contains(id) else { return nil }
        guard isEmbed(id),
            domID(of: id) == node.ref.id,
            kind.matches(self[embed: id])
        else { return nil }
        return id
    }

    // MARK: - Paint

    func blockSelfRect(_ id: LayoutID) -> Rect {
        guard !hasExtraNodes(id), !holdsReplacedElement(id) else { return contentRect(id) }
        let zoom: CGFloat = zoom(id)
        let box: BoxStyle = domView(id).style.computed.box
        let padding: EdgeInsets = box.spacing.padding.scaled(by: zoom)
        let clamped: EdgeInsets = EdgeInsets(
            top: max(0, padding.top) + (itemCell(id)?.inset ?? 0),
            right: max(0, padding.right),
            bottom: max(0, padding.bottom),
            left: max(0, padding.left)
        )
        let border: EdgeInsets = box.decoration.border.usedWidths.scaled(by: zoom)
        return contentRect(id).outset(by: clamped).outset(by: border)
    }

    @MainActor
    func blockPaintCaret(_ id: LayoutID, scrolledBy offset: CGFloat, into items: inout [DisplayOp]) {
        guard let el = domView(id).element, el.isFocused,
            el.attributes["contenteditable"] != nil || el.tag == "textarea"
        else { return }
        if el.tag == "textarea" {
            let caret: Rect = textAreaCaret(id).translated(dx: 0, dy: -offset)
            guard caret.top > y(id) - 1, caret.bottom < y(id) + height(id) + 1 else { return }
            return items.append(drawCursor(origin: Point(x: caret.left, y: caret.top), height: caret.bottom - caret.top, offset: 0))
        }
        if let last: LayoutID = lastTextLayout(id) {
            items.append(drawCursor(
                origin: Point(x: x(last), y: y(last)),
                height: height(last),
                offset: textTextWidth(last)
            ))
        } else {
            items.append(drawCursor(origin: Point(x: x(id), y: y(id)), height: height(id), offset: 0))
        }
    }

    private func textAreaCaret(_ id: LayoutID) -> Rect {
        let height: CGFloat = lineHeight(of: id)
        let text: String = inputs.children(domID(of: id)).compactMap({ inputs.text($0) }).joined()
        let breaks: Int = text.reversed().prefix(while: { $0.isNewline }).count
        guard let last: LayoutID = lastTextLayout(id) else {
            return Self.caret(x: x(id), y: y(id) + CGFloat(breaks) * height, height: height)
        }
        if breaks == 0 { return Self.caret(x: x(last) + textTextWidth(last), y: y(last), height: self.height(last)) }
        return Self.caret(x: x(id), y: y(last) + CGFloat(breaks) * height, height: height)
    }

    private static func caret(x: CGFloat, y: CGFloat, height: CGFloat) -> Rect {
        return Rect(left: x, top: y, right: x, bottom: y + height)
    }

    private func lineHeight(of id: LayoutID) -> CGFloat {
        return childrenIDs(of: id).first(where: { isLine($0) }).map({ self.height($0) }) ?? fontFor(id, zoom: zoom(id)).linespace
    }

    @MainActor
    func blockPaintScrollbar(_ id: LayoutID, scrolledBy offset: CGFloat) -> [DisplayOp] {
        let contentHeight: CGFloat = blockContentHeight(id)
        guard domView(id).style.computed.layout.overflow == .scroll,
            contentHeight > height(id)
        else { return [] }
        let barWidth: CGFloat = 8
        let ratio: CGFloat = height(id) / contentHeight
        let barHeight: CGFloat = ratio * height(id)
        let barTop: CGFloat = y(id) + (offset / contentHeight) * height(id)
        let barRect: Rect = Rect(
            left: x(id) + width(id) - barWidth, top: barTop,
            right: x(id) + width(id), bottom: barTop + barHeight)
        return [.rect(rect: barRect, color: BrowserColor(cssName: inputs.forcedColors(domID(of: id)) ? ForcedColor.canvasText : "gray"))]
    }

    func blockShouldPaint(_ id: LayoutID) -> Bool {
        if domView(id).text != nil { return true }
        guard let el = domView(id).element else { return true }
        return el.tag != "input" && el.tag != "button" && el.tag != "img" && el.tag != "iframe" && el.tag != "canvas"
    }

    mutating func blockStyle(_ id: LayoutID) -> BlockStyle {
        if isAnonymousBox(id) {
            let computed: ComputedStyle = domView(id).style.computed
            var spacing: BoxStyle.Spacing = hasExtraNodes(id) ? .initial : computed.box.spacing
            spacing.padding = .zero
            return BlockStyle(style: computed, size: BoxStyle.initial.size, spacing: spacing)
        }
        let revision: UInt64 = domView(id).style.revision
        let paint: BlockPaint = self[block: id].paint
        if let cachedStyle = paint.style, paint.styleRevision == revision {
            profiler.count("layout.block.style.cache.hit")
            return cachedStyle
        }
        profiler.count("layout.block.style.cache.miss")
        let computed: ComputedStyle = domView(id).style.computed
        let style: BlockStyle = BlockStyle(style: computed, size: computed.box.size, spacing: computed.box.spacing)
        self[block: id].paint.style = style
        self[block: id].paint.styleRevision = revision
        return style
    }

    // MARK: - Cursor

    private func lastTextLayout(_ id: LayoutID) -> LayoutID? {
        var pending: [LayoutID] = childrenIDs(of: id)
        while let last: LayoutID = pending.popLast() {
            if isText(last) { return last }
            pending.append(contentsOf: childrenIDs(of: last))
        }
        return nil
    }

    // MARK: - Scroll

    @MainActor
    func blockScrollOffset(_ id: LayoutID, in dom: DOMTree) -> CGFloat {
        guard domView(id).element != nil,
            domView(id).style.computed.layout.overflow == .scroll
        else { return 0 }
        let offset: CGFloat = dom.side.scrollOffsets[domID(of: id)] ?? 0
        return min(offset, blockScrollRange(id))
    }

    func blockScrollRange(_ id: LayoutID) -> CGFloat {
        return max(0, blockContentHeight(id) - height(id))
    }

    func blockContentHeight(_ id: LayoutID) -> CGFloat {
        return self[block: id].sizing.contentHeight
    }
}

// MARK: - Embed match

enum EmbedMatch {
    case image
    case input
    case button
    case iframe
    case canvas

    func matches(_ data: EmbedData) -> Bool {
        switch (self, data) {
        case (.image, .image), (.input, .input), (.button, .button),
            (.iframe, .iframe), (.canvas, .canvas):
            return true
        default:
            return false
        }
    }
}

// MARK: - Block child build

private struct BlockChildBuild {
    var built: [LayoutID] = []
    var previous: LayoutID?
    var inlineRun: [LayoutDOMView] = []
    var pendingRunIn: LayoutElementView?
}

// MARK: - BlockPool

private struct BlockPool {
    private var blocks: [NodeID: LayoutID]

    init(_ blocks: [NodeID: LayoutID]) {
        self.blocks = blocks
    }

    mutating func take(_ node: NodeID) -> LayoutID? {
        return blocks.removeValue(forKey: node)
    }
}

// MARK: - InlineStep

private enum InlineStep {
    case enter(LayoutDOMView)
    case leave(NodeID)
}

// MARK: - Inline placement

private struct InlinePlacementContext {
    let parent: LayoutID
    var objects: [Int: LayoutHandle]
    var objectsChanged: Bool = false
    var boxes: InlineBoxPlacement = InlineBoxPlacement()
}

private struct PendingInlineBox {
    let edge: InlineBoxEdge
    let width: CGFloat
}

private struct InlineBoxPlacement {
    var events: [InlineFlowEvent] = []
    var pending: [PendingInlineBox] = []
    var open: [NodeID] = []
    var unrecordedChildren: Int = 0

    var pendingWidth: CGFloat {
        return pending.reduce(0, { $0 + $1.width })
    }

    mutating func noteChild() {
        guard !events.isEmpty || !pending.isEmpty || !open.isEmpty else {
            unrecordedChildren += 1
            return
        }
        commitPending()
        events.append(.child)
    }

    mutating func close(_ edge: InlineBoxEdge, width: CGFloat) {
        if pending.contains(where: { $0.edge.dom == edge.dom }) {
            commitPending()
        }
        recordEarlierChildren()
        events.append(.close(dom: edge.dom, width: width, closes: !edge.isCut))
        if let index: Int = open.lastIndex(of: edge.dom) {
            open.remove(at: index)
        }
    }

    mutating func breakLine() -> [InlineFlowEvent] {
        if !open.isEmpty {
            recordEarlierChildren()
        }
        for dom in open.reversed() {
            events.append(.close(dom: dom, width: 0, closes: false))
        }
        let finished: [InlineFlowEvent] = events
        events = open.map({ .open(dom: $0, width: 0, opens: false) })
        unrecordedChildren = 0
        return finished
    }

    mutating func commitPending() {
        guard !pending.isEmpty else { return }
        recordEarlierChildren()
        for box in pending {
            events.append(.open(dom: box.edge.dom, width: box.width, opens: !box.edge.isCut))
            open.append(box.edge.dom)
        }
        pending.removeAll(keepingCapacity: true)
    }

    private mutating func recordEarlierChildren() {
        guard unrecordedChildren > 0 else { return }
        events.insert(contentsOf: Array(repeating: InlineFlowEvent.child, count: unrecordedChildren), at: 0)
        unrecordedChildren = 0
    }
}

private struct PendingTextStyle {
    let node: NodeID
    let font: BrowserFont
    let extent: InlineExtent
}

private struct PendingText {
    let style: PendingTextStyle
    let start: Int
    var count: Int
    var advance: InlineAdvance
}

// MARK: - InlineAdvance

struct InlineAdvance {
    var width: CGFloat
    var space: CGFloat

    var total: CGFloat { width + space }
}

private struct InlineLineContent {
    var children: [LayoutID] = []
    var pending: PendingText? = nil
    var reuseText: [LayoutID] = []
    var advances: [InlineAdvance] = []
    var boxes: [InlineBox] = []
}

private struct InlinePlacementState {
    var lines: [LayoutID] = []
    var currentLine: LayoutID? = nil
    var content: InlineLineContent = InlineLineContent()
    var cursor: LineCursor = LineCursor()
}

private struct LineCursor {
    var x: CGFloat = 0
    var band: LineBand = LineBand()
    var floats: FloatExclusions = .none
    var strut: InlineExtent = .none
}

private struct LineBand {
    var top: CGFloat = 0
    var insets: LineFloatInsets = .zero
    var extent: InlineExtent = .none
    var strut: InlineExtent = .none

    func grown(_ added: InlineExtent, on strut: InlineExtent) -> InlineExtent {
        return added.isNone ? extent : extent.union(added).union(strut)
    }
}

private struct LinePool {
    private let lines: [LayoutID]
    private var next: Int = 0

    init(_ lines: [LayoutID]) {
        self.lines = lines
    }

    mutating func take() -> LayoutID? {
        guard next < lines.count else { return nil }
        let line: LayoutID = lines[next]
        next += 1
        return line
    }
}

struct InlinePlacement {
    private var context: InlinePlacementContext
    private var state: InlinePlacementState = InlinePlacementState()
    private var pool: LinePool
    private var previousChanged: Bool = false
    private let collectsBoxes: Bool

    init(
        parent: LayoutID,
        reusableLines: [LayoutID],
        objects: [Int: LayoutHandle],
        collectsBoxes: Bool = false
    ) {
        self.context = InlinePlacementContext(parent: parent, objects: objects)
        self.pool = LinePool(reusableLines)
        self.collectsBoxes = collectsBoxes
    }

    var parent: LayoutID { context.parent }
    var lines: [LayoutID] { state.lines }
    var currentLine: LayoutID? { state.currentLine }
    var children: [LayoutID] { state.content.children }
    var buildsBoxes: Bool { collectsBoxes }
    var objects: [Int: LayoutHandle] { context.objects }
    var objectsChanged: Bool { context.objectsChanged }

    func object(at index: Int) -> LayoutHandle? {
        return context.objects[index]
    }

    mutating func setObject(_ object: LayoutHandle, at index: Int) {
        context.objects[index] = object
        context.objectsChanged = true
    }
    var cursorX: CGFloat {
        get { state.cursor.x }
        set { state.cursor.x = newValue }
    }

    func lineWidth(_ blockWidth: CGFloat) -> CGFloat {
        return blockWidth - state.cursor.band.insets.left - state.cursor.band.insets.right
    }

    mutating func wrap(around floats: FloatExclusions, from top: CGFloat) {
        state.cursor.floats = floats
        state.cursor.band.top = top
    }

    mutating func stand(on strut: InlineExtent) {
        state.cursor.strut = strut
    }

    mutating func growStrut(_ extent: InlineExtent) {
        guard !extent.isNone else { return }
        state.cursor.band.strut = state.cursor.band.strut.union(extent)
        grow(extent)
    }

    var floats: FloatExclusions { state.cursor.floats }

    var strut: InlineExtent { state.cursor.strut }

    var lineLeft: CGFloat { state.cursor.band.insets.left }

    var lineTop: CGFloat { state.cursor.band.top + state.cursor.band.insets.gap }

    var lineBottom: CGFloat { lineTop + state.cursor.band.extent.height }

    mutating func avoid(_ floats: FloatExclusions) {
        state.cursor.floats = floats
        grow(.none)
    }

    func fits(_ width: CGFloat, extent: InlineExtent, blockWidth: CGFloat) -> Bool {
        guard !state.cursor.floats.isEmpty else { return cursorX + width <= lineWidth(blockWidth) + InlineLinePlan.rounding }
        let band: LineBand = state.cursor.band
        let insets: LineFloatInsets = state.cursor.floats.insets(
            top: band.top,
            gap: band.insets.gap,
            height: band.grown(extent, on: state.cursor.strut).height
        )
        return cursorX + width <= blockWidth - insets.left - insets.right + InlineLinePlan.rounding
    }

    mutating func grow(_ extent: InlineExtent) {
        state.cursor.band.extent = state.cursor.band.grown(extent, on: state.cursor.strut)
        guard !state.cursor.floats.isEmpty else { return }
        let band: LineBand = state.cursor.band
        state.cursor.band.insets = state.cursor.floats.insets(
            top: band.top,
            gap: band.insets.gap,
            height: band.extent.height
        )
    }

    mutating func makeRoom(
        for width: CGFloat,
        extent: InlineExtent,
        blockWidth: CGFloat,
        in tree: inout LayoutTree
    ) {
        let dropsInstead: Bool = !state.cursor.floats.isEmpty && lineIsEmpty
        if !dropsInstead, !lineIsEmpty, !fits(width, extent: extent, blockWidth: blockWidth) {
            endLine(in: &tree)
        }
        dropBelowFloats(toFit: width, extent: extent, blockWidth: blockWidth)
        grow(extent)
    }

    /// CSS 2.1 §9.5: a shortened line box too small for any content moves down
    /// until some content fits or no more floats are beside it.
    mutating func dropBelowFloats(toFit width: CGFloat, extent: InlineExtent, blockWidth: CGFloat) {
        guard !state.cursor.floats.isEmpty, lineIsEmpty else { return }
        let floats: FloatExclusions = state.cursor.floats
        let height: CGFloat = state.cursor.band.grown(extent, on: state.cursor.strut).height
        while !fits(width, extent: extent, blockWidth: blockWidth),
            let next: CGFloat = floats.nextTop(
                after: state.cursor.band.top + state.cursor.band.insets.gap,
                height: height
            )
        {
            let top: CGFloat = state.cursor.band.top
            state.cursor.band.insets = floats.insets(top: top, gap: FloatExclusions.gap(from: top, to: next), height: height)
        }
    }

    var lineIsEmpty: Bool {
        return state.content.children.isEmpty
            && state.content.pending == nil
            && state.content.boxes.isEmpty
    }

    private mutating func startCursor() {
        state.cursor.x = context.boxes.pendingWidth
        state.cursor.band.extent = .none
        state.cursor.band.strut = .none
        state.cursor.band.insets = state.cursor.floats.insets(top: state.cursor.band.top, gap: 0, height: 0)
    }

    mutating func start(in tree: inout LayoutTree) {
        let previous: LayoutID? = state.lines.last
        if let line: LayoutID = pool.take() {
            let reuseText: [LayoutID] = tree.childrenIDs(of: line).filter({ tree.isText($0) })
            previousChanged = tree.resetLine(line, previous: previous)
            state.currentLine = line
            state.content = InlineLineContent(reuseText: reuseText)
        } else {
            state.currentLine = tree.makeLine(
                dom: tree.domID(of: context.parent),
                parent: context.parent,
                previous: previous
            )
            previousChanged = true
            state.content = InlineLineContent()
        }
        startCursor()
    }

    @discardableResult
    mutating func start(
        at line: LayoutID,
        previous: LayoutID?,
        in tree: inout LayoutTree
    ) -> Bool {
        let reuseText: [LayoutID] = tree.childrenIDs(of: line).filter({ tree.isText($0) })
        previousChanged = tree.resetLine(line, previous: previous)
        state.currentLine = line
        state.content = InlineLineContent(reuseText: reuseText)
        startCursor()
        return previousChanged
    }

    mutating func endLine(in tree: inout LayoutTree) {
        guard let line: LayoutID = state.currentLine else { return }
        flushText(in: &tree)
        commitLine(line, in: &tree)
        state.lines.append(line)
        start(in: &tree)
    }

    mutating func finish(in tree: inout LayoutTree) {
        guard let line: LayoutID = state.currentLine else { return }
        flushText(in: &tree)
        commitLine(line, in: &tree)
        state.lines.append(line)
        state.currentLine = nil
        state.content = InlineLineContent()
    }

    mutating func appendText(_ item: InlineTextItem, _ advance: InlineAdvance, index: Int, in tree: inout LayoutTree) {
        let font: BrowserFont = item.font
        let style: PendingTextStyle = PendingTextStyle(node: item.run.node, font: font, extent: item.run.lineFont.extent)
        if var pending: PendingText = state.content.pending,
            pending.style.node == style.node,
            pending.style.font == style.font,
            index == pending.start + pending.count,
            !item.hasSoftHypen
        {
            pending.count += 1
            pending.advance = InlineAdvance(width: pending.advance.total + advance.width, space: advance.space)
            state.content.pending = pending
            return
        }
        flushText(in: &tree)
        state.content.pending = PendingText(
            style: style,
            start: index,
            count: 1,
            advance: advance
        )
    }

    mutating func flushText(in tree: inout LayoutTree) {
        guard let pending: PendingText = state.content.pending,
            let line: LayoutID = state.currentLine
        else { return }
        let previous: LayoutID? = state.content.children.last
        let fragment: TextFragment = TextFragment(
            block: context.parent,
            start: pending.start,
            count: pending.count
        )
        if collectsBoxes {
            state.content.boxes.append(
                InlineBox(
                    dom: pending.style.node,
                    fragment: fragment,
                    geometry: InlineBoxGeometry(x: 0, y: 0, width: pending.advance.total),
                    text: InlineBoxText(
                        payload: TextPayload(word: "", display: nil, fontOverride: nil),
                        font: pending.style.font,
                        ascent: pending.style.extent.ascent,
                        descent: pending.style.extent.descent
                    )
                )
            )
            context.boxes.noteChild()
            state.content.advances.append(pending.advance)
            state.content.pending = nil
            return
        }
        let text: LayoutID
        if state.content.reuseText.isEmpty {
            text = tree.makeText(
                TextData(
                    payload: TextPayload(word: "", display: nil, fontOverride: nil),
                    fragment: fragment,
                    metrics: TextMetrics(width: pending.advance.total, whiteSpace: .normal, measured: true)
                ),
                dom: pending.style.node,
                parent: line,
                previous: previous
            )
        } else {
            text = state.content.reuseText.removeFirst()
            tree[text: text].fragment = fragment
            tree[text: text].payload.word = ""
            tree[text: text].payload.display = nil
            tree[text: text].metrics.width = pending.advance.total
            tree[text: text].metrics.measured = true
        }
        tree.setFontAndPrevious(
            pending.style.font,
            previous: previous,
            measuredWidth: nil,
            for: text
        )
        tree.setTextExtent(pending.style.extent, for: text)
        context.boxes.noteChild()
        state.content.children.append(text)
        state.content.advances.append(pending.advance)
        state.content.pending = nil
    }

    mutating func append(_ child: LayoutID, _ advance: InlineAdvance) {
        context.boxes.noteChild()
        state.content.children.append(child)
        state.content.advances.append(advance)
    }

    mutating func openBox(_ edge: InlineBoxEdge, width: CGFloat, in tree: inout LayoutTree) {
        flushText(in: &tree)
        context.boxes.pending.append(PendingInlineBox(edge: edge, width: width))
        state.cursor.x += width
    }

    // CSS 2.1 §9.4.2: a box that starts right before a line break starts on the line with the break.
    mutating func openWaitingBoxes(in tree: inout LayoutTree) {
        flushText(in: &tree)
        context.boxes.commitPending()
    }

    mutating func closeBox(_ edge: InlineBoxEdge, width: CGFloat, in tree: inout LayoutTree) {
        flushText(in: &tree)
        context.boxes.close(edge, width: width)
        state.cursor.x += width
    }

    func opensOnThisLine(_ dom: NodeID) -> Bool {
        return context.boxes.events.contains(where: { (event: InlineFlowEvent) -> Bool in
            guard case .open(dom, _, opens: true) = event else { return false }
            return true
        })
    }

    private mutating func commitLine(_ line: LayoutID, in tree: inout LayoutTree) {
        tree[line: line].content.inlineWidths = state.content.advances.map({ $0.total })
        tree[line: line].content.spaces = state.content.advances.map({ $0.space })
        tree[line: line].content.boxes = state.content.boxes
        tree[line: line].content.holdsBoxes = state.content.children.contains(where: { !tree.isText($0) })
        let band: LineBand = state.cursor.band
        if tree[line: line].placement.floatInsets != band.insets {
            tree[line: line].placement.floatInsets = band.insets
            tree.markField(.x, at: line)
            tree.markField(.y, at: line)
            tree.markField(.width, at: line)
        }
        // CSS 2.1 §9.4.2: a line without text, boxes, breaks, margins, padding or borders has no height.
        let isEmpty: Bool = lineIsEmpty && band.strut.isNone
        tree.setStrut(isEmpty ? .none : state.cursor.strut.union(band.strut), of: line)
        state.cursor.band.top += band.insets.gap + band.extent.height
        let events: [InlineFlowEvent] = context.boxes.breakLine()
        if tree[line: line].inlineBoxes.events != events {
            tree[line: line].inlineBoxes.events = events
            tree.markField(.x, at: line)
        }
        profiler.measure("layout.inline.place.lineChildren", {
            tree.setLineChildrenField(
                state.content.children,
                of: line,
                previousChanged: previousChanged
            )
        })
    }
}
