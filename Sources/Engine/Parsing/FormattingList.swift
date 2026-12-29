// MARK: - FormattingList

// HTML §13.2.4.3 "The list of active formatting elements"
struct FormattingList {
    struct Item {
        var entry: OpenElements.Entry
        var isOpen: Bool
    }

    // A marker is nil.
    private var items: [Item?] = []

    var isResumable: Bool {
        return items.last.flatMap({ $0 }).map({ !$0.isOpen }) ?? false
    }

    subscript(index: Int) -> Item? { items[index] }

    func index(of id: NodeID) -> Int? {
        return items.lastIndex(where: { $0?.entry.id == id })
    }

    // The items with this tag after the last marker, the newest first.
    func indices(of tag: String) -> [Int] {
        var found: [Int] = []
        for index: Int in items.indices.reversed() {
            guard let item: Item = items[index] else { break }
            if item.entry.tag == tag { found.append(index) }
        }
        return found
    }

    // HTML §13.2.4.3 "reconstruct the active formatting elements": all that have ended since the last one that is open.
    var resumed: Range<Int> {
        var start: Int = items.count
        while start > 0, let item: Item = items[start - 1], !item.isOpen { start -= 1 }
        return start..<items.count
    }

    // MARK: - Changing the list

    mutating func add(_ entry: OpenElements.Entry) {
        items.append(Item(entry: entry, isOpen: true))
    }

    mutating func insert(_ entry: OpenElements.Entry, at index: Int) {
        items.insert(Item(entry: entry, isOpen: true), at: index)
    }

    mutating func replace(_ index: Int, with entry: OpenElements.Entry) {
        items[index] = Item(entry: entry, isOpen: true)
    }

    mutating func remove(at index: Int) {
        items.remove(at: index)
    }

    mutating func addMarker() {
        items.append(nil)
    }

    mutating func clearToMarker() {
        while let last: Item? = items.popLast(), last != nil {}
    }

    mutating func noteEnd(of id: NodeID) {
        if let index: Int = index(of: id) { items[index]?.isOpen = false }
    }
}
