import Foundation

enum LayoutInputTable {
    static let structuralStyleProperties: StylePropertySet = [
        .display, .position, .float, .clear, .direction, .textAlign, .whiteSpace, .aspectRatio, .minWidth, .minHeight, .maxWidth, .maxHeight,
    ]

    private static let spacingProperties: StylePropertySet = [
        .marginTop, .marginRight, .marginBottom, .marginLeft, .paddingTop, .paddingRight, .paddingBottom, .paddingLeft,
    ]

    static func inputs(
        for id: LayoutID,
        field: LayoutField,
        in tree: LayoutTree
    ) -> [FieldKey] {
        switch tree[node: id].kind {
        case .document:
            return documentInputs(id, field, in: tree)
        case .block:
            let keys: [FieldKey] = blockInputs(id, field, in: tree)
            return tree.isAnonymousItem(id) && [.x, .y, .width].contains(field) ? keys.filter({ !isSpacingKey($0) }) : keys
        case .line:
            return lineInputs(id, field, in: tree)
        case .text:
            return textInputs(id, field, in: tree)
        case .embed:
            return embedInputs(id, field, in: tree)
        }
    }

    // MARK: - Document

    private static func documentInputs(
        _ id: LayoutID,
        _ field: LayoutField,
        in tree: LayoutTree
    ) -> [FieldKey] {
        switch field {
        case .zoom, .children:
            return []
        case .width, .x, .y:
            return [.layout(id, .zoom)]
        case .height:
            guard let child: LayoutID = tree.childrenIDs(of: id).first else { return [] }
            let childDom: NodeID = tree.domID(of: child)
            return [
                .layout(child, .height),
                .style(childDom, .paddingTop),
                .style(childDom, .paddingBottom),
                .style(childDom, .borderWidth),
                .style(childDom, .borderStyle),
            ]
        case .previous, .font, .ascent, .descent, .inlineContent:
            return []
        }
    }

    // MARK: - Block

    private static func blockInputs(
        _ id: LayoutID,
        _ field: LayoutField,
        in tree: LayoutTree
    ) -> [FieldKey] {
        let dom: NodeID = tree.domID(of: id)
        let isInlineBox: Bool = tree.isInlineBox(id)
        let parent: LayoutID? = tree.blockAround(id)
        switch field {
        case .previous:
            return []
        case .zoom:
            var keys: [FieldKey] = [.style(dom, .zoom)]
            if let parent { keys.insert(.layout(parent, .zoom), at: 0) }
            return keys
        case .x:
            var keys: [FieldKey] = [
                .layout(id, .zoom),
                .style(dom, .paddingLeft),
                .style(dom, .marginLeft),
                .style(dom, .borderWidth),
                .style(dom, .borderStyle),
                .style(dom, .position),
                .style(dom, .left),
                .style(dom, .right),
                .style(dom, .float),
            ]
            if let parent, !isInlineBox { keys.insert(.layout(parent, .x), at: 0) }
            keys += tree.containingBoxKeys(of: id, along: [.x, .width])
            if tree.blockFloating(id).side == .right {
                keys += [
                    .style(dom, .paddingRight),
                    .style(dom, .marginRight),
                    .style(dom, .width),
                    .style(dom, .boxSizing),
                ]
                if let parent { keys.append(.layout(parent, .width)) }
            }
            return keys
        case .y:
            var keys: [FieldKey] = [
                .layout(id, .previous),
                .layout(id, .zoom),
                .style(dom, .paddingTop),
                .style(dom, .top),
                .style(dom, .marginTop),
                .style(dom, .borderWidth),
                .style(dom, .borderStyle),
                .style(dom, .clear),
            ]
            if let parent, !isInlineBox { keys.insert(.layout(parent, .y), at: 0) }
            keys += tree.containingBoxKeys(of: id, along: [.y, .height])
            if tree.isOutOfFlow(id) { keys += [.style(dom, .bottom), .style(dom, .marginBottom), .style(dom, .paddingBottom)] }
            let isItem: Bool = parent.map({ tree.placesOwnChildren($0) }) ?? false
            var sibling: LayoutID? = isItem ? nil : tree.previousID(of: id)
            while let skipped: LayoutID = sibling, tree.isOutOfFlow(skipped) {
                keys.append(.style(tree.domID(of: skipped), .position))
                sibling = tree.previousID(of: skipped)
            }
            if let previous: LayoutID = sibling {
                let previousDom: NodeID = tree.domID(of: previous)
                keys += [
                    .layout(previous, .y),
                    .layout(previous, .height),
                    .style(previousDom, .position),
                    .style(previousDom, .marginBottom),
                    .style(previousDom, .paddingBottom),
                    .style(previousDom, .borderWidth),
                    .style(previousDom, .borderStyle),
                ]
            }
            return keys
        case .width:
            var keys: [FieldKey] = [
                .layout(id, .zoom),
                .style(dom, .paddingLeft),
                .style(dom, .paddingRight),
                .style(dom, .marginLeft),
                .style(dom, .marginRight),
                .style(dom, .borderWidth),
                .style(dom, .borderStyle),
                .style(dom, .width),
                .style(dom, .minWidth),
                .style(dom, .maxWidth),
                .style(dom, .boxSizing),
                .style(dom, .display),
                .style(dom, .position),
                .style(dom, .left),
                .style(dom, .right),
            ]
            if let parent { keys.insert(.layout(parent, .width), at: 0) }
            keys += tree.containingBoxKeys(of: id, along: [.x, .width])
            return keys
        case .inlineContent:
            return blockContentInputs(id, in: tree)
        case .children:
            return tree.blockChildrenInputs(id)
        case .height:
            return tree.blockHeightInputs(id)
        case .font, .ascent, .descent:
            return []
        }
    }

    // CSS 2.1 §9.2.1.1: an anonymous box has no margins and no padding. Saka names it after the first node inside it.
    private static func isSpacingKey(_ key: FieldKey) -> Bool {
        guard case .style(_, let property) = key.target else { return false }
        return spacingProperties.contains(property)
    }

    private static func blockContentInputs(
        _ id: LayoutID,
        in tree: LayoutTree
    ) -> [FieldKey] {
        return tree.inlineContentInputs(id)
    }

    // MARK: - Line

    private static func lineInputs(
        _ id: LayoutID,
        _ field: LayoutField,
        in tree: LayoutTree
    ) -> [FieldKey] {
        let parent: LayoutID? = tree.parentID(of: id)
        switch field {
        case .zoom:
            return parent.map({ [.layout($0, .zoom)] }) ?? []
        case .width:
            return parent.map({ [.layout($0, .width)] }) ?? []
        case .x:
            return parent.map({ [.layout($0, .x)] }) ?? []
        case .y:
            var keys: [FieldKey] = parent.map({ [.layout($0, .y)] }) ?? []
            if let previous: LayoutID = tree.previousID(of: id) {
                keys += [.layout(previous, .y), .layout(previous, .height)]
            }
            return keys
        case .height:
            return [.layout(id, .ascent), .layout(id, .descent)]
        case .ascent:
            return lineChildKeys(id, in: tree, field: .ascent)
        case .descent:
            return lineChildKeys(id, in: tree, field: .descent)
        case .children, .previous, .font, .inlineContent:
            return []
        }
    }

    private static func lineChildKeys(
        _ id: LayoutID,
        in tree: LayoutTree,
        field: LayoutField
    ) -> [FieldKey] {
        return tree.children(of: id).map({ .layout($0, field) })
    }

    // MARK: - Text

    private static func textInputs(
        _ id: LayoutID,
        _ field: LayoutField,
        in tree: LayoutTree
    ) -> [FieldKey] {
        let dom: NodeID = tree.domID(of: id)
        switch field {
        case .zoom:
            var keys: [FieldKey] = [.style(dom, .zoom)]
            if let parent: LayoutID = tree.parentID(of: id) {
                keys.append(.layout(parent, .zoom))
            }
            return keys
        case .font:
            return [.layout(id, .zoom)] + fontInputs(for: dom, in: tree.inputs)
        case .width, .height, .ascent, .descent:
            return [.layout(id, .font)]
        case .x, .y, .children, .previous, .inlineContent:
            return []
        }
    }

    // MARK: - Embed

    private static func embedInputs(
        _ id: LayoutID,
        _ field: LayoutField,
        in tree: LayoutTree
    ) -> [FieldKey] {
        let dom: NodeID = tree.domID(of: id)
        let parent: LayoutID? = tree.parentID(of: id)
        let data: EmbedData
        if case .embed(let value) = tree[node: id].kind {
            data = value
        } else {
            preconditionFailure("LayoutInputTable.embedInputs on non-embed node")
        }
        switch field {
        case .zoom:
            var keys: [FieldKey] = [.style(dom, .zoom)]
            if let parent { keys.insert(.layout(parent, .zoom), at: 0) }
            return keys
        case .font:
            return [.layout(id, .zoom)] + fontInputs(for: dom, in: tree.inputs)
        case .children, .x, .y, .previous, .inlineContent:
            return []
        case .width:
            return embedWidthInputs(id, dom: dom, data: data) + containerWidths(of: id, in: tree)
        case .height:
            var keys: [FieldKey] = embedHeightInputs(id, dom: dom, data: data)
            switch data {
            case .input, .button: keys += containerWidths(of: id, in: tree)
            default: break
            }
            if case .button = data {
                keys += tree.children(of: id).map({ .layout($0, .height) })
            }
            return keys
        case .ascent:
            if case .button = data {
                return [.layout(id, .height), .layout(id, .font)] + boxEdgeKeys(dom)
            }
            return [.layout(id, .height)] + boxEdgeKeys(dom)
        case .descent:
            if case .button = data {
                return [.layout(id, .font)] + boxEdgeKeys(dom)
            }
            return []
        }
    }

    private static func containerWidths(of id: LayoutID, in tree: LayoutTree) -> [FieldKey] {
        guard let line: LayoutID = tree.parentID(of: id) else { return [] }
        let block: LayoutID = tree.parentID(of: line) ?? line
        let container: LayoutID = tree.embedContainer(in: block)
        let keys: [FieldKey] = container == block ? [.layout(block, .width)] : [.layout(block, .width), .layout(container, .width)]
        return keys + (tree.isBlock(block) ? tree.containingBoxKeys(of: block, along: [.width, .height]) : [])
    }

    private static func embedWidthInputs(
        _ id: LayoutID,
        dom: NodeID,
        data: EmbedData
    ) -> [FieldKey] {
        switch data {
        case .image, .canvas:
            return [
                .layout(id, .zoom),
                .style(dom, .aspectRatio),
                .style(dom, .width),
                .style(dom, .height),
            ] + sizeLimitKeys(dom) + sizedByAttributeKeys(dom)
        case .input:
            return inputSizeKeys(id, dom)
        case .button:
            return inputSizeKeys(id, dom) + [.style(dom, .direction), .style(dom, .textAlign)]
        case .iframe:
            return [.layout(id, .zoom), .style(dom, .aspectRatio)] + sizedByAttributeKeys(dom)
        }
    }

    private static func embedHeightInputs(
        _ id: LayoutID,
        dom: NodeID,
        data: EmbedData
    ) -> [FieldKey] {
        switch data {
        case .image, .canvas:
            return [
                .layout(id, .width),
                .layout(id, .zoom),
                .layout(id, .font),
                .style(dom, .aspectRatio),
                .style(dom, .width),
                .style(dom, .height),
            ] + sizeLimitKeys(dom) + sizedByAttributeKeys(dom)
        case .input:
            return inputSizeKeys(id, dom)
        case .button:
            return inputSizeKeys(id, dom)
        case .iframe:
            return [.layout(id, .zoom), .style(dom, .aspectRatio)] + sizedByAttributeKeys(dom)
        }
    }

    // MARK: - Shared

    private static let boxEdgeProperties: [StyleProperty] = [
        .marginRight, .marginLeft,
        .paddingTop, .paddingRight, .paddingBottom, .paddingLeft, .borderWidth, .borderStyle,
    ]

    static func boxEdgeKeys(_ dom: NodeID) -> [FieldKey] {
        return boxEdgeProperties.map({ .style(dom, $0) })
    }

    private static func inputSizeKeys(_ id: LayoutID, _ dom: NodeID) -> [FieldKey] {
        return [.layout(id, .font), .layout(id, .zoom)] + embedSizeKeys(dom)
    }

    static func embedSizeKeys(_ dom: NodeID) -> [FieldKey] {
        let keys: [FieldKey] = [.style(dom, .zoom), .style(dom, .width), .style(dom, .height), .style(dom, .aspectRatio)]
        return keys + sizeLimitKeys(dom) + sizedByAttributeKeys(dom)
    }

    private static func sizeLimitKeys(_ dom: NodeID) -> [FieldKey] {
        return [.style(dom, .minWidth), .style(dom, .minHeight), .style(dom, .maxWidth), .style(dom, .maxHeight)]
    }

    private static func sizedByAttributeKeys(_ dom: NodeID) -> [FieldKey] {
        return [.style(dom, .boxSizing), .style(dom, .contentVisibility)] + boxEdgeKeys(dom)
    }
}
