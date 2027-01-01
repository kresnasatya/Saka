@testable import Engine

// MARK: - Styles

extension LayoutTestPage {
    // CSSOM §9 "getComputedStyle()"
    func style(_ name: String, of element: String = "x") -> String {
        return frame.resolvedStyle(name, of: node(element))
    }

    // DOM §4.2.6 "querySelectorAll()": the IDs of the elements, or their tags.
    func found(_ selector: String) -> String {
        let list: [any CSSSelector] = (try? CSSParser(selector).selectorList()) ?? []
        var snapshot: StyleSnapshot = frame.querySnapshot()
        if list.contains(where: { $0.readsValidity }) { fillValidity(&snapshot, from: frame.dom) }
        fillHas(&snapshot, selectors: list.flatMap({ $0.hasSelectors }))
        return treeToList(frame.nodes).compactMap({ (node: DOMRef) -> String? in
            guard let element: ElementRef = node.element, let index: Int = snapshot.index(of: node.id), list.contains(where: { $0.matches(snapshot, index) }) else { return nil }
            return element.attributes["id"] ?? element.tag.uppercased()
        }).joined(separator: ",")
    }
}
