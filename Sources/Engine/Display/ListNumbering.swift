import Foundation

// MARK: - ListNumbering

struct ListNumbering {
    private var known: [NodeID: [NodeID: Int]] = [:]

    mutating func number(of item: PaintNodeRef) -> Int {
        guard let owner: PaintNodeRef = Self.owner(of: item) else { return 1 }
        if let numbers: [NodeID: Int] = known[owner.id] { return numbers[item.id] ?? 1 }
        let numbers: [NodeID: Int] = Self.numbers(in: owner)
        known[owner.id] = numbers
        return numbers[item.id] ?? 1
    }

    // HTML §4.4.8: the list around an item, or its parent when there is none.
    private static func owner(of item: PaintNodeRef) -> PaintNodeRef? {
        var current: PaintNodeRef? = item.parent
        while let outer: PaintNodeRef = current {
            if ListHints.isList(outer.tag) { return outer }
            current = outer.parent
        }
        return item.parent
    }

    // HTML §4.4.5 and §4.4.8: the number of each item that is shown.
    private static func numbers(in owner: PaintNodeRef) -> [NodeID: Int] {
        let items: [PaintNodeRef] = items(of: owner)
        let list: PaintNodeRef? = owner.tag == "ol" ? owner : nil
        let isReversed: Bool = list?.attributes["reversed"] != nil
        let range: ClosedRange<Int> = Int(Int32.min)...Int(Int32.max)
        var next: Int = integer(list?.attributes["start"]) ?? (isReversed ? items.count : 1)
        var numbers: [NodeID: Int] = [:]
        numbers.reserveCapacity(items.count)
        for item: PaintNodeRef in items {
            if item.tag == "li", let value: Int = integer(item.attributes["value"]) { next = value }
            next = min(max(next, range.lowerBound), range.upperBound)
            numbers[item.id] = next
            next += isReversed ? -1 : 1
        }
        return numbers
    }

    private static func items(of owner: PaintNodeRef) -> [PaintNodeRef] {
        var items: [PaintNodeRef] = []
        var pending: [PaintNodeRef] = owner.children.reversed()
        while let node: PaintNodeRef = pending.popLast() {
            guard let tag: String = node.tag, node.style.computed.layout.display != .none else { continue }
            if tag == "li" || node.style.computed.layout.display == .listItem {
                items.append(node)
            } else if !ListHints.isList(tag) {
                pending.append(contentsOf: node.children.reversed())
            }
        }
        return items
    }

    // HTML §2.3.4.1: the spaces before the number and everything after it are ignored.
    private static func integer(_ text: String?) -> Int? {
        guard let trimmed: Substring = text?.drop(while: { $0.isWhitespace }), let first: Character = trimmed.first else { return nil }
        let hasSign: Bool = first == "-" || first == "+"
        let digits: Substring = trimmed.dropFirst(hasSign ? 1 : 0).prefix(while: { $0.isASCII && $0.isNumber })
        return GridValueScanner.integer((hasSign ? String(first) : "") + digits).map({ Int(Int32(clamping: $0)) })
    }
}
