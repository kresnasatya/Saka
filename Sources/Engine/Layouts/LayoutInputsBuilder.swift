import Foundation

// MARK: - LayoutInputsBuilder

enum LayoutInputsBuilder {
    static func build(dom: DOMTree) -> LayoutInputs {
        return build(dom: dom, previous: nil)
    }

    static func build(dom: DOMTree, previous: LayoutInputs?) -> LayoutInputs {
        let changes: LayoutDomChanges = LayoutDomChanges.collect(dom: dom, previous: previous)
        var columns: StyleColumns = StyleColumns(styles: dom.styleColumn, marks: dom.takeStyleMarks())
        let inputs: LayoutInputs = apply(changes, previous: previous, styles: &columns)
        dom.install(columns.result())
        return inputs
    }

    static func apply(_ changes: LayoutDomChanges, previous: LayoutInputs?, styles: inout StyleColumns) -> LayoutInputs {
        var nodes: [LayoutInput?] = changes.reusesPrevious ? previous?.nodes ?? [] : []
        var styleChanges: [NodeID: StylePropertySet] = changes.reusesPrevious ? previous?.styleChanges ?? [:] : [:]
        let count: Int = changes.count
        if nodes.count < count {
            nodes.append(contentsOf: repeatElement(nil, count: count - nodes.count))
        }
        var hasSpacingPercentages: Bool = changes.reusesPrevious ? previous?.hasSpacingPercentages ?? false : false
        var restyled: [Int] = []
        var touched: Int = 0
        var cursor: Int = 0
        for index in 0..<count {
            var dom: LayoutDomNode? = nil
            if cursor < changes.nodes.count, changes.nodes[cursor].id.index == index {
                dom = changes.nodes[cursor]
                cursor += 1
            }
            let old: LayoutInput? = nodes[index]
            if dom == nil {
                guard let old else { continue }
                if old.style.revision == styles.revision(index) { continue }
            } else if dom?.part == nil {
                nodes[index] = nil
                continue
            }
            touched += 1
            let id: NodeID = NodeID(index: index)
            let layoutChanges: StylePropertySet = styles.takeLayoutChanges(index)
            if !layoutChanges.isEmpty { styleChanges[id, default: []].formUnion(layoutChanges) }
            let content: LayoutInputContent? = dom?.part?.content ?? old?.content
            let parent: NodeID? = dom?.part?.node.parent ?? old?.node.parent
            if content?.tag != nil { restyled.append(index) }
            var fontOwner: Int = index
            if content?.text != nil, let parent, parent.index < count { fontOwner = parent.index }
            var style: LayoutInputStyle = LayoutInputStyle(
                shared: styles.shared(index),
                font: styles.text(fontOwner).font,
                revision: styles.revision(index)
            )
            if style.computed.box.spacing.hasPercentages {
                hasSpacingPercentages = true
                if let length: CGFloat = old?.style.percentages?.length { style = style.resolvingPercentages(in: length) ?? style }
            }
            let forcedColors: Bool = styles.usesForcedColors(index)
            guard let part: LayoutDomPart = dom?.part else {
                nodes[index] = old?.restyled(style, forcedColors: forcedColors)
                profiler.count("layout.inputs.style")
                continue
            }
            profiler.count("layout.inputs.rebuilt")
            var media: LayoutInputMedia = part.media
            media.forcedColors = forcedColors
            nodes[index] = LayoutInput(node: part.node, content: part.content, style: style, media: media)
        }
        for parent in restyled {
            refreshTextFonts(of: parent, styles: styles, nodes: &nodes)
        }
        if count > touched {
            profiler.count("layout.inputs.reused", by: count - touched)
        }
        return LayoutInputs(
            nodes: nodes,
            styleChanges: styleChanges,
            key: changes.key,
            page: PageLayoutInputs(mode: changes.mode, hasSpacingPercentages: hasSpacingPercentages)
        )
    }

    private static func refreshTextFonts(of parent: Int, styles: StyleColumns, nodes: inout [LayoutInput?]) {
        guard let input: LayoutInput = nodes[parent] else { return }
        let font: TextStyle.Font = styles.text(parent).font
        for child in input.node.children {
            let index: Int = child.index
            guard index < nodes.count, let current: LayoutInput = nodes[index], current.content.text != nil, current.style.font != font
            else { continue }
            var style: LayoutInputStyle = current.style
            style.font = font
            nodes[index] = current.restyled(style, forcedColors: current.media.forcedColors)
        }
    }
}
