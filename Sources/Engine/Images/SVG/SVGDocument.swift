import Foundation

// MARK: - SVGDocument

struct SVGDocument {
    struct Element {
        let name: String
        let attributes: [String: String]
        let parent: Int?
        var end: Int
    }

    private(set) var elements: [Element] = []
    private(set) var ids: [String: Int] = [:]
    private(set) var css: String = ""

    init(_ data: Data) throws {
        var scanner: XMLTagScanner = XMLTagScanner(data)
        var open: [Int] = []
        while let tag: XMLTag = try scanner.next() {
            guard case .start(let name, let attributes) = tag else {
                elements[open.removeLast()].end = elements.count
                continue
            }
            if name == "style", Self.isCSS(attributes["type"]) {
                css += try scanner.characterData() + "\n"
            }
            let index: Int = elements.count
            if let id: String = attributes["id"], ids[id] == nil { ids[id] = index }
            elements.append(Element(name: name, attributes: attributes, parent: open.last, end: index + 1))
            open.append(index)
        }
        guard elements.first?.name == "svg" else { throw XMLTagScanner.Malformed() }
    }

    func children(of index: Int) -> [Int] {
        var children: [Int] = []
        var child: Int = index + 1
        while child < elements[index].end {
            children.append(child)
            child = elements[child].end
        }
        return children
    }

    // SVG 2 §6.2: the type attribute defaults to text/css, and other types are not processed.
    private static func isCSS(_ type: String?) -> Bool {
        guard let type: String, !type.isEmpty else { return true }
        return type.trimmingCharacters(in: .whitespaces).lowercased() == "text/css"
    }
}
