import Foundation

// MARK: - SVGStylesheet

struct SVGStylesheet {
    private let rules: [(selector: any CSSSelector, body: [String: String])]
    private let snapshot: StyleSnapshot

    init(_ document: SVGDocument) {
        self.rules = CSSParser(document.css).parse().rules
            .filter({ ($0.0 == nil || $0.0 == MediaFeatures.anyScreen) && $0.1.hasSelectors.isEmpty })
            .map({ (selector: $0.1, body: $0.2) })
            .sorted(by: { $0.selector.priority < $1.selector.priority })
        self.snapshot = Self.snapshot(of: rules.isEmpty ? [] : document.elements)
    }

    // SVG 2 §6.6: presentation attributes come before every style rule, with specificity 0.
    func properties(of index: Int, in document: SVGDocument) -> [String: String] {
        let attributes: [String: String] = document.elements[index].attributes
        var properties: [String: String] = attributes
        for rule in rules where rule.selector.matches(snapshot, index) {
            Self.apply(rule.body, to: &properties)
        }
        if let style: String = attributes["style"] {
            Self.apply(CSSParser(style).body(), to: &properties)
        }
        return properties
    }

    private static func apply(_ body: [String: String], to properties: inout [String: String]) {
        for (name, value) in body where name != "fill" || SVGPaint(value) != nil {
            properties[name] = value
        }
    }

    private static func snapshot(of elements: [SVGDocument.Element]) -> StyleSnapshot {
        let nodes: [StyleNode?] = elements.enumerated().map({ (index: Int, element: SVGDocument.Element) -> StyleNode? in
            StyleNode(
                identity: StyleIdentity(id: NodeID(raw: UInt32(truncatingIfNeeded: index)), parent: element.parent, children: []),
                content: StyleContent(tag: element.name.lowercased(), attributes: element.attributes, text: nil),
                state: StyleState(isFocused: false, isFocusVisible: false, isHovered: false, satisfiedHas: [])
            )
        })
        return StyleSnapshot(nodes: nodes, indexByID: [:], root: 0, revision: 0)
    }
}
