// MARK: - OpenElements

// HTML §13.2.4.2 "The stack of open elements"
struct OpenElements {
    struct Entry {
        let id: NodeID
        let tag: String
    }

    enum Scope {
        case any
        case listItem
        case button
        case table
    }

    private(set) var entries: [Entry]
    private var counts: [String: Int]
    var form: NodeID?
    var formatting: FormattingList

    init(root: NodeID) {
        self.entries = [Entry(id: root, tag: "html")]
        self.counts = ["html": 1]
        self.form = nil
        self.formatting = FormattingList()
    }

    var count: Int { entries.count }
    var last: Entry { entries[entries.count - 1] }

    func contains(_ tag: String) -> Bool {
        return (counts[tag] ?? 0) > 0
    }

    // MARK: - Changing the stack

    mutating func push(_ entry: Entry) {
        entries.append(entry)
        counts[entry.tag, default: 0] += 1
        if TagCategory.boundsFormatting.contains(entry.tag) { formatting.addMarker() }
    }

    mutating func pop() -> Entry {
        let entry: Entry = entries.removeLast()
        counts[entry.tag, default: 1] -= 1
        if TagCategory.boundsFormatting.contains(entry.tag) { formatting.clearToMarker() }
        if TagCategory.formatting.contains(entry.tag) { formatting.noteEnd(of: entry.id) }
        return entry
    }

    mutating func replace(_ range: Range<Int>, with new: [Entry]) {
        for entry: Entry in entries[range] { counts[entry.tag, default: 1] -= 1 }
        for entry: Entry in new { counts[entry.tag, default: 0] += 1 }
        entries.replaceSubrange(range, with: new)
    }

    // MARK: - Looking for an element

    func index(of tag: String, in scope: Scope) -> Int? {
        return contains(tag) ? index(in: scope, where: { $0 == tag }) : nil
    }

    func index(ofAny tags: Set<String>, in scope: Scope) -> Int? {
        return tags.contains(where: { contains($0) }) ? index(in: scope, where: { tags.contains($0) }) : nil
    }

    private func index(in scope: Scope, where matches: (String) -> Bool) -> Int? {
        for index: Int in entries.indices.reversed() {
            let tag: String = entries[index].tag
            if matches(tag) { return index }
            if OpenElements.bounds(tag, scope) { return nil }
        }
        return nil
    }

    // HTML §13.2.6.4.7 "li" and "dd", "dt": the search passes ordinary elements, and address, div and p.
    func indexOfItem(_ tags: Set<String>) -> Int? {
        guard tags.contains(where: { contains($0) }) else { return nil }
        for index: Int in entries.indices.reversed() {
            let tag: String = entries[index].tag
            if tags.contains(tag) { return index }
            if TagCategory.special.contains(tag), !["address", "div", "p"].contains(tag) { return nil }
        }
        return nil
    }

    // HTML §13.2.6.4.7 "Any other end tag"
    func indexOfOrdinary(_ name: String) -> Int? {
        guard contains(name) else { return nil }
        for index: Int in entries.indices.reversed() {
            if entries[index].tag == name { return index }
            if TagCategory.special.contains(entries[index].tag) { return nil }
        }
        return nil
    }

    func outermost(of tags: Set<String>, from base: Int) -> Int? {
        var found: Int? = nil
        for index: Int in (base..<max(base, entries.count)).reversed() {
            let tag: String = entries[index].tag
            if tag == "body" || OpenElements.bounds(tag, .table) { return found }
            if tags.contains(tag) { found = index }
        }
        return found
    }

    // HTML §13.2.6.4.9 to §13.2.6.4.14: the last table, section, row or template that is still open.
    var tableContext: Int? {
        return entries.lastIndex(where: { ["table", "tr", "template"].contains($0.tag) || TagCategory.sections.contains($0.tag) })
    }

    // HTML §13.2.6.4.9, §13.2.6.4.13 and §13.2.6.4.14: in a table, but not in a caption or a cell.
    var isInTable: Bool {
        guard let context: Int = tableContext, entries[context].tag != "template" else { return false }
        return !entries[context...].contains(where: { ["td", "th", "caption"].contains($0.tag) })
    }

    // HTML §13.2.6.5: an end tag looks through the SVG or MathML around it first.
    func indexInForeignContent(_ name: String) -> Int? {
        guard isLastForeign else { return nil }
        for index: Int in entries.indices.reversed() {
            if entries[index].tag == name { return index }
            if TagCategory.foreignRoots.contains(entries[index].tag) { return nil }
        }
        return nil
    }

    // HTML §13.2.6: a start tag inside an integration point, such as foreignObject, follows the rules for HTML.
    var isInForeignContent: Bool {
        return hasForeignRoot(above: entries.count)
    }

    // HTML §13.2.6: the integration point itself is still an SVG or MathML element.
    var isLastForeign: Bool {
        return isForeign(at: entries.count - 1)
    }

    func isForeign(at index: Int) -> Bool {
        return TagCategory.foreignRoots.contains(entries[index].tag) || hasForeignRoot(above: index)
    }

    private func hasForeignRoot(above end: Int) -> Bool {
        guard TagCategory.foreignRoots.contains(where: { contains($0) }) else { return false }
        for entry: Entry in entries[..<end].reversed() {
            if TagCategory.integrationPoints.contains(entry.tag) { return false }
            if TagCategory.foreignRoots.contains(entry.tag) { return true }
        }
        return false
    }

    // HTML §13.2.4.2 "have a particular element in scope"
    private static func bounds(_ tag: String, _ scope: Scope) -> Bool {
        switch scope {
        case .any: return TagCategory.scopeBounds.contains(tag)
        case .listItem: return tag == "ol" || tag == "ul" || TagCategory.scopeBounds.contains(tag)
        case .button: return tag == "button" || TagCategory.scopeBounds.contains(tag)
        case .table: return tag == "html" || tag == "table" || tag == "template"
        }
    }
}
