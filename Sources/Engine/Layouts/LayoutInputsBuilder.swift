import Foundation

// MARK: - LayoutInputsBuilder

@MainActor
enum LayoutInputsBuilder {
    static func build(dom: DOMTree) -> LayoutInputs {
        return build(dom: dom, previous: nil)
    }

    static func build(dom: DOMTree, previous: LayoutInputs?) -> LayoutInputs {
        let reusable: LayoutInputs?
        let baseline: UInt64
        if let previous, let key: LayoutInputsKey = previous.key,
            key.document == dom.id,
            key.imageRevision == dom.side.images.revision
        {
            reusable = previous
            baseline = key.domRevision
        } else {
            reusable = nil
            baseline = 0
        }
        var nodes: [LayoutInput?] = reusable?.nodes ?? []
        var styleChanges: [NodeID: StylePropertySet] = reusable?.styleChanges ?? [:]
        let count: Int = dom.nodeCount
        if nodes.count < count {
            nodes.append(contentsOf: repeatElement(nil, count: count - nodes.count))
        }
        var hasPercentages: Bool = reusable?.spacing.hasPercentages ?? false
        var restyled: [NodeID] = []
        var touched: Int = 0
        for index in 0..<count {
            let id: NodeID = NodeID(raw: UInt32(index))
            let unchanged: Bool = dom.changeRevision(of: id) <= baseline
            if unchanged, let oldRevision: UInt64 = nodes[index]?.style.revision,
                oldRevision == dom.styleRevision(of: id)
            {
                continue
            }
            guard let node: DOMNode = dom.node(id) else {
                nodes[index] = nil
                continue
            }
            touched += 1
            let changes: StylePropertySet = dom[style: id].takeLayoutChanges()
            if !changes.isEmpty { styleChanges[id, default: []].formUnion(changes) }
            if node.element != nil { restyled.append(id) }
            var fontOwner: NodeID = id
            if node.text != nil, let parent: NodeID = dom.flatParent(of: id), dom.contains(parent) { fontOwner = parent }
            var style: LayoutInputStyle = LayoutInputStyle(
                shared: dom[style: id].shared,
                font: dom[style: fontOwner].computed.text.font,
                revision: dom.styleRevision(of: id)
            )
            if style.computed.box.spacing.hasPercentages {
                hasPercentages = true
                if let length: CGFloat = nodes[index]?.style.percentages?.length { style = style.resolvingPercentages(in: length) ?? style }
            }
            if unchanged, let old: LayoutInput = nodes[index] {
                nodes[index] = old.restyled(style, forcedColors: usesForcedColors(dom.ref(id)))
                profiler.count("layout.inputs.style")
                continue
            }
            profiler.count("layout.inputs.rebuilt")
            let element: ElementData? = node.element
            let ref: DOMRef = dom.ref(id)
            let elementRef: ElementRef? = ref.element
            nodes[index] = LayoutInput(
                node: LayoutInputNode(
                    parent: dom.flatParent(of: id),
                    children: renderedChildren(of: id, in: dom),
                    isFocused: ref.isFocused,
                    isFocusVisible: ref.isFocusVisible
                ),
                content: LayoutInputContent(
                    tag: element?.tag,
                    attributes: element?.attributes ?? [:],
                    text: node.text?.text,
                    isChecked: element?.isChecked ?? false
                ),
                style: style,
                media: LayoutInputMedia(
                    image: elementRef?.image,
                    isIframe: element?.tag == "iframe",
                    isCanvas: element?.tag == "canvas",
                    forcedColors: usesForcedColors(ref)
                )
            )
        }
        for parent in restyled {
            refreshTextFonts(of: parent, in: dom, nodes: &nodes)
        }
        if count > touched {
            profiler.count("layout.inputs.reused", by: count - touched)
        }
        return LayoutInputs(
            nodes: nodes,
            styleChanges: styleChanges,
            key: LayoutInputsKey(
                document: dom.id,
                domRevision: dom.revision,
                imageRevision: dom.side.images.revision,
                styleEpoch: dom.styleEpoch
            ),
            page: PageLayoutInputs(mode: dom.mode, spacing: SpacingInputs(hasPercentages: hasPercentages))
        )
    }

    private static func refreshTextFonts(of parent: NodeID, in dom: DOMTree, nodes: inout [LayoutInput?]) {
        guard let font: TextStyle.Font = nodes[Int(parent.raw)]?.style.computed.text.font else { return }
        for child in dom.flatChildren(of: parent) where dom.isText(child) {
            let index: Int = Int(child.raw)
            guard index < nodes.count, let current: LayoutInput = nodes[index], current.style.font != font
            else { continue }
            var style: LayoutInputStyle = current.style
            style.font = font
            nodes[index] = current.restyled(style, forcedColors: current.media.forcedColors)
        }
    }

    private static func renderedChildren(of id: NodeID, in dom: DOMTree) -> [NodeID] {
        let children: [NodeID] = dom.flatChildren(of: id)
        guard children.contains(where: { dom.isComment($0) }) else { return children }
        return children.filter({ !dom.isComment($0) })
    }
}
