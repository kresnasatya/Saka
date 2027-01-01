import Foundation

// MARK: - SVGStylesheet

struct SVGStylesheet {
    private let rules: [(selector: any CSSSelector, body: [String: String])]
    private let snapshot: StyleSnapshot

    init(_ document: SVGDocument) {
        let usable: [RuleIndex.Rule] = CSSParser(document.css).parse().rules
            .filter({ $0.0 == nil && $0.1.hasSelectors.isEmpty })
        self.rules = CascadeOrder.sorted(usable).map({ (selector: $0.1, body: $0.2) })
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
        var previous: [Int?: NodeID] = [:]
        let nodes: [StyleNode?] = elements.enumerated().map({ (index: Int, element: SVGDocument.Element) -> StyleNode? in
            let id: NodeID = NodeID(index: index)
            defer { previous[element.parent] = id }
            return StyleNode(
                identity: StyleIdentity(id: id, parent: element.parent.map({ NodeID(index: $0) }), children: []),
                content: StyleContent(tag: element.name.lowercased(), attributes: element.attributes, text: nil),
                state: StyleState(interaction: InteractionFlags(), isChecked: false, satisfiedHas: [], isValid: nil),
                previousElement: previous[element.parent]
            )
        })
        return StyleSnapshot(nodes: nodes, root: 0, revision: 0, isQuirky: false)
    }
}
