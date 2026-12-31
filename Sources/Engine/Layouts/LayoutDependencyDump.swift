import Foundation

#if DEBUG
@MainActor
func dumpDependencies(_ document: LaidOutDocument, _ id: LayoutID, indent: Int = 0) {
    let tree: LayoutTree = document.tree
    let padding: String = String(repeating: "  ", count: indent)
    print("\(padding)\(tree.kind(id)) \(String(describing: document.domRef(id)))")
    for field in LayoutField.allCases where tree.isUsed(field, at: id) {
        let inputs: String = LayoutInputTable
            .inputs(for: id, field: field, in: tree)
            .map({ $0.description })
            .sorted()
            .joined(separator: ", ")
        let dirty: Bool = tree.isDirty(field, at: id)
        print("\(padding)  \(field.name) dirty=\(dirty) inputs=[\(inputs)]")
    }
    for child in tree.childrenIDs(of: id) {
        dumpDependencies(document, child, indent: indent + 1)
    }
}
#endif
