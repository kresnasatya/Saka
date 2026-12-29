import Foundation

// MARK: - InlineSpacePass

extension LayoutTree {
    // MARK: - Collecting

    private func lastPiece(in items: [InlineItem]) -> Int? {
        return items.lastIndex(where: { (item: InlineItem) -> Bool in
            switch item {
            case .boxEdge, .float, .absolute: return false
            case .embed(let element, _): return !isHiddenInput(element)
            case .text, .box, .lineBreak: return true
            }
        })
    }

    private func isHiddenInput(_ element: LayoutElementView) -> Bool {
        return element.tag == "input" && element.attributes["type"]?.lowercased() == "hidden"
    }

    // CSS Text 3 §4.1.2: a space at the start of a line is dropped.
    private func changeLastSpacing(in items: inout [InlineItem], _ change: (inout InlineSpacing) -> Void) {
        guard let index: Int = lastPiece(in: items) else { return }
        switch items[index] {
        case .text(var item):
            change(&item.spacing)
            items[index] = .text(item)
        case .embed(let element, var spacing):
            change(&spacing)
            items[index] = .embed(element, spacing)
        case .box(let element, var spacing):
            change(&spacing)
            items[index] = .box(element, spacing)
        case .boxEdge, .float, .absolute, .lineBreak: return
        }
    }

    func noteSpace(before run: InlineTextRun, in items: inout [InlineItem]) {
        changeLastSpacing(in: &items, { $0.add(.of(run.node.id), wraps: run.whiteSpace.wraps) })
    }

    func noteSpace(betweenWordsOf run: InlineTextRun, in items: inout [InlineItem]) {
        guard let index: Int = lastPiece(in: items), case .text(let item) = items[index], item.run.node.id == run.node.id else { return }
        changeLastSpacing(in: &items, { $0.add(.own, wraps: run.whiteSpace.wraps) })
    }

    func noteBreak(in items: inout [InlineItem]) {
        changeLastSpacing(in: &items, { $0.breaksAfter = true })
    }

    // CSS Text 3 §5.1: the element around the space decides whether the line may break there. Next to a box
    // without a space, the line may break unless both sides forbid it.
    func canBreak(after items: [InlineItem], beforeEmbed: Bool, wraps: Bool) -> Bool {
        guard let index: Int = lastPiece(in: items) else { return true }
        let spacing: InlineSpacing
        let previousWraps: Bool
        switch items[index] {
        case .text(let item):
            spacing = item.spacing
            previousWraps = item.run.whiteSpace.wraps
        case .embed(let element, let last), .box(let element, let last):
            spacing = last
            previousWraps = self.wraps(around: element.id)
        case .boxEdge, .float, .absolute, .lineBreak: return true
        }
        if spacing.breaksAfter { return true }
        switch spacing.space {
        case .own: return previousWraps
        case .of(let node): return self.wraps(around: node)
        case .none:
            if case .text(let item) = items[index], !beforeEmbed { return item.run.whiteSpace.endsInBreak(item.word) }
            return previousWraps || wraps
        }
    }

    func wraps(around node: NodeID) -> Bool {
        return inputs.style(inputs.inheritedStyleOwner(node)).text.whiteSpace.wraps
    }

    // MARK: - Widths

    func spaceWidth(_ space: InlineSpace, font: @autoclosure () -> BrowserFont, zoom: CGFloat) -> CGFloat {
        switch space {
        case .none: return 0
        case .own: return font().spaceWidth
        case .of(let node): return fontFor(node, zoom: zoom).spaceWidth
        }
    }

    func spaceWidth(after item: InlineTextItem, zoom: CGFloat) -> CGFloat {
        return spaceWidth(item.spacing.space, font: item.font, zoom: zoom)
    }

    // CSS Text 3 §4.1.2: preserved spaces at the end of a line hang, so they need no room in it.
    func widthInLine(of item: InlineTextItem, measured: CGFloat) -> CGFloat {
        guard item.run.whiteSpace.endsInBreak(item.word) else { return measured }
        let end: String.Index = item.word.lastIndex(where: { !$0.separatesWords }).map({ item.word.index(after: $0) }) ?? item.word.startIndex
        return end == item.word.startIndex ? 0 : item.font.measure(String(item.word[..<end]))
    }

    func unbreakableWidth(from index: Int, measured: CGFloat, in items: [InlineItem], zoom: CGFloat) -> CGFloat {
        var width: CGFloat = measured
        var opened: CGFloat = 0
        var last: Int = index
        for next: Int in (index + 1)..<max(items.count, index + 1) {
            switch items[next] {
            case .text(let item):
                guard !item.spacing.breaksBefore else { return width }
                width += opened + spaceWidth(after: items[last], zoom: zoom) + widthInLine(of: item, measured: item.measuredWidth ?? item.font.measure(item.display ?? item.word))
                opened = 0
                last = next
            case .embed(let element, let spacing):
                guard !spacing.breaksBefore else { return width }
                width += opened + spaceWidth(after: items[last], zoom: zoom)
                    + embedLineWidth(element, available: ContainingSize(width: 0, height: nil), zoom: zoom)
                opened = 0
                last = next
            case .box(let element, let spacing):
                guard !spacing.breaksBefore else { return width }
                width += opened + spaceWidth(after: items[last], zoom: zoom)
                    + blockWidths(domView(element.id), zoom: zoom, available: 0).maxContent
                opened = 0
                last = next
            case .boxEdge(let edge):
                if edge.side == .start { opened += boxEdgeWidth(edge, zoom: zoom) } else { width += boxEdgeWidth(edge, zoom: zoom) }
            case .float, .absolute: continue
            case .lineBreak: return width
            }
        }
        return width
    }

    func spaceWidth(after item: InlineItem, zoom: CGFloat) -> CGFloat {
        switch item {
        case .text(let text): return spaceWidth(after: text, zoom: zoom)
        case .embed(let element, let spacing), .box(let element, let spacing):
            return spaceWidth(spacing.space, font: surroundingTextFont(of: element.id, zoom: zoom), zoom: zoom)
        case .boxEdge, .float, .absolute, .lineBreak: return 0
        }
    }

    // MARK: - Lines

    func spaceAfter(childAt index: Int, in line: LayoutID) -> CGFloat {
        let spaces: [CGFloat] = self[line: line].content.spaces
        return index < spaces.count ? spaces[index] : spaceAfterButtonPiece(at: index, in: line)
    }

    private func spaceAfterButtonPiece(at index: Int, in line: LayoutID) -> CGFloat {
        let pieces: [LayoutID] = childrenIDs(of: line)
        if isText(pieces[index]) { return font(pieces[index]).spaceWidth }
        guard index + 1 < pieces.count else { return 0 }
        let next: LayoutID = pieces[index + 1]
        if isText(next) { return font(next).spaceWidth }
        return surroundingTextFont(of: domID(of: next), zoom: zoom(line)).spaceWidth
    }
}
