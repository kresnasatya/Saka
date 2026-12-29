// MARK: - HTMLParser + Closing

extension HTMLParser {
    func close(from index: Int) {
        while open.count > max(index, base) {
            let entry: OpenElements.Entry = open.pop()
            attach(entry, at: open.count - 1)
        }
    }

    private func closeImplied(except kept: Set<String> = []) {
        while TagCategory.implied.contains(open.last.tag), !kept.contains(open.last.tag) {
            close(from: open.count - 1)
        }
    }

    private func closeForeignContent() {
        while open.isInForeignContent { close(from: open.count - 1) }
    }

    // MARK: - End tags

    // HTML §13.2.6.4.7: an end tag without an element of its own closes nothing.
    func closeElement(_ name: String) {
        if open.isInForeignContent, name == "p" || name == "br" { closeForeignContent() }
        if let index: Int = open.indexInForeignContent(name) { return close(from: index) }
        switch name {
        case "body", "html": return
        case "br": addTag("br")
        case "p": closeParagraph()
        case "form": closeForm()
        case "template": closeTemplate()
        case "li": close(open.index(of: name, in: .listItem))
        case _ where TagCategory.headings.contains(name): close(open.index(ofAny: TagCategory.headings, in: .any))
        case _ where TagCategory.formatting.contains(name): closeFormatting(name)
        case _ where TagCategory.closedInScope.contains(name): close(open.index(of: name, in: .any))
        case _ where TagCategory.closedInTable.contains(name): close(open.index(of: name, in: .table))
        default: close(open.indexOfOrdinary(name))
        }
    }

    private func close(_ index: Int?) {
        if let index: Int, index >= base { close(from: index) }
    }

    private func closeParagraph() {
        if let index: Int = open.index(of: "p", in: .button) { return close(from: index) }
        attach(OpenElements.Entry(id: dom.createElement(tag: "p", attributes: [:]), tag: "p"), at: open.count - 1)
    }

    // HTML §13.2.6.4.4: the end tag of a template also closes everything that is still open in it.
    private func closeTemplate() {
        close(open.entries.lastIndex(where: { $0.tag == "template" }))
    }

    // HTML §13.2.6.4.7 "form": elements that are still open in the form stay open.
    private func closeForm() {
        guard let index: Int = open.index(of: "form", in: .any) else {
            if !open.contains("template") { open.form = nil }
            return
        }
        guard !open.contains("template") else { return close(from: index) }
        open.form = nil
        closeImplied()
        guard index < open.count - 1 else { return close(from: index) }
        attach(open.entries[index], at: index - 1)
        attach(open.entries[index + 1], at: index)
        open.replace(index..<(index + 1), with: [])
    }

    // MARK: - Formatting

    // HTML §13.2.6.4.7 "The adoption agency algorithm"
    private func closeFormatting(_ name: String) {
        for _ in 0..<8 {
            guard let index: Int = open.index(of: name, in: .any) else { return }
            let inside: ArraySlice<OpenElements.Entry> = open.entries[(index + 1)...]
            guard let block: Int = inside.firstIndex(where: { TagCategory.special.contains($0.tag) }) else {
                let kept: [OpenElements.Entry] = inside.filter({ TagCategory.formatting.contains($0.tag) })
                close(from: index)
                for entry: OpenElements.Entry in kept { open.push(copy(of: entry)) }
                return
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
        let between: [OpenElements.Entry] = open.entries[(index + 1)..<block].filter({ TagCategory.formatting.contains($0.tag) })
        let inner: OpenElements.Entry = copy(of: formatting)
        let holder: NodeID = dom.holder(of: target.id)
        let children: [NodeID] = dom.children(of: holder)
        dom.setChildren([], of: holder)
        for child: NodeID in children { dom.append(child, to: inner.id) }
        open.replace(index..<(block + 1), with: between.suffix(3).map({ copy(of: $0) }) + [target, inner])
    }

    private func copy(of entry: OpenElements.Entry) -> OpenElements.Entry {
        let list: AttributeList = dom.element(entry.id)?.list ?? AttributeList([:])
        return OpenElements.Entry(id: dom.createElement(tag: entry.tag, list: list), tag: entry.tag)
    }

    // MARK: - Start tags

    // HTML §13.2.6.4.7: some start tags close what is open before them. False when the tag itself is ignored.
    func makeRoom(for tag: String) -> Bool {
        if open.isInForeignContent {
            guard TagCategory.endsForeignContent.contains(tag) else { return true }
            closeForeignContent()
        }
        if tag == "li" { close(open.indexOfItem(["li"])) }
        if tag == "dd" || tag == "dt" { close(open.indexOfItem(["dd", "dt"])) }
        if tag == "form", open.form != nil, !open.contains("template") { return false }
        if tag == "form", open.isInTable { return true }
        if TagCategory.closesParagraph.contains(tag) || (tag == "table" && dom.links.documents.pageDoctype != nil) {
            close(open.index(of: "p", in: .button))
        }
        if let parts: Set<String> = TagCategory.closedParts(by: tag) { return makeRoomInTable(for: tag, closing: parts) }
        if tag == "table", open.isInTable {
            guard let table: Int = open.index(of: tag, in: .table), table >= base else { return false }
            close(from: table)
        }
        switch tag {
        case _ where TagCategory.headings.contains(tag):
            if TagCategory.headings.contains(open.last.tag) { close(from: open.count - 1) }
        case "a", "nobr": closeFormatting(tag)
        case "button": close(open.index(of: tag, in: .any))
        case "rb", "rtc": if open.index(of: "ruby", in: .any) != nil { closeImplied() }
        case "rt", "rp": if open.index(of: "ruby", in: .any) != nil { closeImplied(except: ["rtc"]) }
        default: return makeRoomInSelect(for: tag)
        }
        return true
    }

    // HTML §13.2.6.4.9 to §13.2.6.4.15: a part of a table closes the parts before it, and adds the ones
    // around it that the page leaves out. Outside of a table it is ignored.
    private func makeRoomInTable(for tag: String, closing parts: Set<String>) -> Bool {
        if let index: Int = open.outermost(of: parts, from: base) { close(from: index) }
        guard fitsFragment(tag) else { return false }
        if tag == "col", open.last.tag == "colgroup" { return true }
        guard let context: Int = open.tableContext else { return false }
        if open.entries[context].tag == "template" { return context == open.count - 1 }
        close(from: context + 1)
        let holders: Set<String> = TagCategory.holders(of: tag)
        if tag == "col", open.last.tag == "table" { add("colgroup") }
        if tag == "td" || tag == "th" || tag == "tr", open.last.tag == "table" { add("tbody") }
        if tag == "td" || tag == "th", TagCategory.sections.contains(open.last.tag) { add("tr") }
        return holders.contains(open.last.tag)
    }

    // HTML §13.4: in a fragment without a table of its own, only what its context element can hold counts.
    private func fitsFragment(_ tag: String) -> Bool {
        let holder: Int = open.entries.lastIndex(where: { $0.tag == "table" || $0.tag == "template" }) ?? 0
        guard base > 1, holder < base else { return true }
        switch open.entries[base - 1].tag {
        case "table", "template": return true
        case "tbody", "tfoot", "thead": return ["tr", "td", "th"].contains(tag)
        case "tr": return ["td", "th"].contains(tag)
        case "colgroup": return tag == "col"
        default: return false
        }
    }

    private func add(_ tag: String) {
        open.push(OpenElements.Entry(id: dom.createElement(tag: tag, attributes: [:]), tag: tag))
    }

    // HTML §13.2.6.4.12: anything but a col ends a colgroup.
    func leaveColumnGroup(for tag: String?) {
        guard open.last.tag == "colgroup", !["col", "/col", "/colgroup", "template", "/template"].contains(tag) else { return }
        close(from: open.count - 1)
    }

    // HTML §13.2.6.4.7 "input", "hr", "select", "option" and "optgroup"
    private func makeRoomInSelect(for tag: String) -> Bool {
        guard ["input", "hr", "select", "option", "optgroup"].contains(tag) else { return true }
        guard let select: Int = open.index(of: "select", in: .any) else {
            if tag.hasPrefix("opt"), open.last.tag == "option" { close(from: open.count - 1) }
            return true
        }
        switch tag {
        case "input", "select": close(from: select)
        case "option": closeImplied(except: ["optgroup"])
        default: closeImplied()
        }
        return tag != "select"
    }
}
