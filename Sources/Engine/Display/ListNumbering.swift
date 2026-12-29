import Foundation

// MARK: - ListNumbering

@MainActor
struct ListNumbering {
    private var known: [NodeID: [NodeID: Int]] = [:]

    mutating func number(of item: DOMRef) -> Int {
        guard let owner: DOMRef = Self.owner(of: item) else { return 1 }
        if let numbers: [NodeID: Int] = known[owner.id] { return numbers[item.id] ?? 1 }
        let numbers: [NodeID: Int] = Self.numbers(in: owner)
        known[owner.id] = numbers
        return numbers[item.id] ?? 1
    }

    // HTML §4.4.8: the list around an item, or its parent when there is none.
    private static func owner(of item: DOMRef) -> DOMRef? {
        var current: DOMRef? = item.parent
        while let outer: DOMRef = current {
            if ListHints.isList(outer.element?.tag) { return outer }
            current = outer.parent
        }
        return item.parent
    }

    // HTML §4.4.5 and §4.4.8: the number of each item that is shown.
    private static func numbers(in owner: DOMRef) -> [NodeID: Int] {
        let items: [DOMRef] = items(of: owner)
        let list: ElementRef? = owner.element.flatMap({ $0.tag == "ol" ? $0 : nil })
        let isReversed: Bool = list?.attributes["reversed"] != nil
        let range: ClosedRange<Int> = Int(Int32.min)...Int(Int32.max)
        var next: Int = integer(list?.attributes["start"]) ?? (isReversed ? items.count : 1)
        var numbers: [NodeID: Int] = [:]
        numbers.reserveCapacity(items.count)
        for item: DOMRef in items {
            if item.element?.tag == "li", let value: Int = integer(item.element?.attributes["value"]) { next = value }
            next = min(max(next, range.lowerBound), range.upperBound)
            numbers[item.id] = next
            next += isReversed ? -1 : 1
        }
        return numbers
    }

    private static func items(of owner: DOMRef) -> [DOMRef] {
        var items: [DOMRef] = []
        var pending: [DOMRef] = owner.children.reversed()
        while let node: DOMRef = pending.popLast() {
            guard let element: ElementRef = node.element, node.style.computed.layout.display != .none else { continue }
            if element.tag == "li" || node.style.computed.layout.display == .listItem {
                items.append(node)
            } else if !ListHints.isList(element.tag) {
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
