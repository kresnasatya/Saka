// MARK: - DocumentSecurityPolicy

struct DocumentSecurityPolicy {
    private var current: ContentSecurityPolicyList
    private var earlier: [NodeID: ContentSecurityPolicyList] = [:]

    init() {
        self.current = ContentSecurityPolicyList()
    }

    // HTML §4.2.5.3 "Content security policy state": a meta element adds its policy when it is
    // inserted. Saka parses the whole page first, so it keeps the older policies for the
    // elements above each meta element.
    @MainActor
    init(header: String?, url: WebURL, document: DOMRef) {
        self.current = ContentSecurityPolicyList(header: header, page: url)
        guard let head: ElementRef = document.children.compactMap({ $0.element }).first(where: { $0.tag == "head" }) else { return }
        var above: [NodeID] = [document.id]
        for node: DOMRef in treeToList(head.ref) {
            above.append(node.id)
            guard let policy: ContentSecurityPolicy = Self.policy(of: node, in: head) else { continue }
            for id: NodeID in above { earlier[id] = current }
            above.removeAll()
            current.append(policy)
        }
    }

    private init(_ list: ContentSecurityPolicyList) {
        self.current = list
    }

    var inherited: DocumentSecurityPolicy { DocumentSecurityPolicy(current) }

    func list(for element: NodeID?) -> ContentSecurityPolicyList {
        return element.flatMap({ earlier[$0] }) ?? current
    }

    mutating func attributeChanged(_ name: String, of element: NodeID) {
        guard name == "src" || name == "href" || name.hasPrefix("on") else { return }
        earlier[element] = nil
    }

    mutating func forget(_ freed: [NodeID]) {
        guard !earlier.isEmpty else { return }
        for id: NodeID in freed { earlier[id] = nil }
    }

    // HTML §4.2.5.3 "Content security policy state": only a child of the head element with a
    // content attribute counts, and its whole value is one policy.
    @MainActor
    private static func policy(of node: DOMRef, in head: ElementRef) -> ContentSecurityPolicy? {
        guard let element: ElementRef = node.element, element.tag == "meta", node.parent?.id == head.id,
            element.attributes["http-equiv"]?.lowercased() == "content-security-policy",
            let content: String = element.attributes["content"]
        else { return nil }
        let policy: ContentSecurityPolicy = ContentSecurityPolicy(content)
        return policy.isEmpty ? nil : policy
    }
}
