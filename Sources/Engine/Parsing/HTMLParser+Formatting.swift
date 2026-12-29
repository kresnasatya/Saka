// MARK: - HTMLParser + Formatting

extension HTMLParser {
    // HTML §13.2.4.3 "reconstruct the active formatting elements"
    func resumeFormatting() {
        guard open.formatting.isResumable else { return }
        for index: Int in open.formatting.resumed {
            guard let item: FormattingList.Item = open.formatting[index] else { continue }
            let entry: OpenElements.Entry = copy(of: item.entry)
            open.push(entry)
            open.formatting.replace(index, with: entry)
        }
    }

    // HTML §13.2.4.3 "push onto the list of active formatting elements": at most three that are the same.
    func noteFormatting(_ entry: OpenElements.Entry) {
        let same: [Int] = open.formatting.indices(of: entry.tag)
        if same.count >= 3 {
            let attributes: [String: String]? = dom.element(entry.id)?.attributes
            let equal: [Int] = same.filter({ open.formatting[$0].flatMap({ dom.element($0.entry.id) })?.attributes == attributes })
            if equal.count >= 3, let oldest: Int = equal.last { open.formatting.remove(at: oldest) }
        }
        open.formatting.add(entry)
    }

    // HTML §13.2.6.4.7 "a": a new link ends the one before it, wherever that is.
    func closeLink() {
        guard let old: OpenElements.Entry = open.formatting.indices(of: "a").first.flatMap({ open.formatting[$0]?.entry }) else { return }
        closeFormatting("a")
        if let index: Int = open.formatting.index(of: old.id) { open.formatting.remove(at: index) }
        if let index: Int = open.entries.lastIndex(where: { $0.id == old.id }) { takeOut(index) }
    }

    // HTML §13.2.6.4.7 "The adoption agency algorithm"
    func closeFormatting(_ name: String) {
        if open.last.tag == name, open.formatting.index(of: open.last.id) == nil { return close(from: open.count - 1) }
        for _ in 0..<8 {
            guard let position: Int = open.formatting.indices(of: name).first, let item: FormattingList.Item = open.formatting[position] else {
                return close(open.indexOfOrdinary(name))
            }
            guard item.isOpen, let index: Int = open.entries.lastIndex(where: { $0.id == item.entry.id }) else {
                return open.formatting.remove(at: position)
            }
            let inside: ArraySlice<OpenElements.Entry> = open.entries[(index + 1)...]
            if inside.contains(where: { TagCategory.scopeBounds.contains($0.tag) }) { return }
            guard let block: Int = inside.firstIndex(where: { TagCategory.special.contains($0.tag) }) else {
                close(from: index)
                return open.formatting.remove(at: position)
            }
            moveFormatting(at: index, into: block)
        }
    }

    private func moveFormatting(at index: Int, into block: Int) {
        let formatting: OpenElements.Entry = open.entries[index]
        let target: OpenElements.Entry = open.entries[block]
        for position: Int in index..<block {
            attach(open.entries[position], at: position - 1)
        }
        let between: [OpenElements.Entry] = copyFormatting(in: (index + 1)..<block)
        let inner: OpenElements.Entry = copy(of: formatting)
        let holder: NodeID = dom.holder(of: target.id)
        let children: [NodeID] = dom.children(of: holder)
        dom.setChildren([], of: holder)
        for child: NodeID in children { dom.append(child, to: inner.id) }
        open.replace(index..<(block + 1), with: between + [target, inner])
        guard let old: Int = open.formatting.index(of: formatting.id) else { return }
        open.formatting.insert(inner, at: between.last.flatMap({ open.formatting.index(of: $0.id) }).map({ $0 + 1 }) ?? old)
        if let old: Int = open.formatting.index(of: formatting.id) { open.formatting.remove(at: old) }
    }

    // The three nearest to the block go on around it. The others end.
    private func copyFormatting(in range: Range<Int>) -> [OpenElements.Entry] {
        var copies: [OpenElements.Entry] = []
        for (distance, entry): (Int, OpenElements.Entry) in open.entries[range].reversed().enumerated() {
            guard let index: Int = open.formatting.index(of: entry.id) else { continue }
            guard distance < 3 else {
                open.formatting.remove(at: index)
                continue
            }
            let copy: OpenElements.Entry = copy(of: entry)
            open.formatting.replace(index, with: copy)
            copies.insert(copy, at: 0)
        }
        return copies
    }

    private func copy(of entry: OpenElements.Entry) -> OpenElements.Entry {
        let list: AttributeList = dom.element(entry.id)?.list ?? AttributeList([:])
        return OpenElements.Entry(id: dom.createElement(tag: entry.tag, list: list), tag: entry.tag)
    }

    // An element leaves the stack, and what is open inside of it stays open.
    func takeOut(_ index: Int) {
        guard index < open.count - 1 else { return close(from: index) }
        attach(open.entries[index], at: index - 1)
        attach(open.entries[index + 1], at: index)
        open.replace(index..<(index + 1), with: [])
    }
}
