import Foundation

// MARK: - LayoutInputs

struct LayoutInputs {
    var nodes: [LayoutInput?]
    var styleChanges: [NodeID: StylePropertySet] = [:]
    var key: LayoutInputsKey? = nil
    var page: PageLayoutInputs = PageLayoutInputs()

    var mode: DocumentMode { page.mode }
    var spacing: SpacingInputs { page.spacing }

    mutating func forget(_ freed: [NodeID]) {
        for id in freed where id.raw < nodes.count {
            nodes[Int(id.raw)] = nil
            styleChanges[id] = nil
        }
    }

    func input(_ id: NodeID) -> LayoutInput? {
        guard id.raw < nodes.count else { return nil }
        return nodes[Int(id.raw)]
    }

    @inline(__always)
    func style(_ id: NodeID) -> ComputedStyle {
        return sharedStyle(id).value
    }

    private func sharedStyle(_ id: NodeID) -> SharedStyle {
        guard id.raw < nodes.count, let shared: SharedStyle = nodes[Int(id.raw)]?.style.shared else {
            preconditionFailure("layout inputs missing node \(id.raw)")
        }
        guard page.spacing.isMeasuringContent else { return shared }
        return nodes[Int(id.raw)]?.style.percentages?.specified ?? shared
    }

    // CSS Sizing 3 §5.2.1: a percentage counts as 0 while a width is found from the content.
    func contentSpacing(_ id: NodeID) -> BoxStyle.Spacing {
        guard let style: LayoutInputStyle = input(id)?.style else {
            preconditionFailure("layout inputs missing node \(id.raw)")
        }
        return style.percentages?.specified.value.box.spacing ?? style.computed.box.spacing
    }

    func contentEdges(_ id: NodeID) -> EdgeInsets {
        return contentSpacing(id).padding + style(id).box.decoration.border.usedWidths
    }

    func edges(_ id: NodeID, _ reading: SpacingReading) -> EdgeInsets {
        switch reading {
        case .used: return style(id).box.paddingAndBorder
        case .content: return contentEdges(id)
        }
    }

    func font(_ id: NodeID) -> TextStyle.Font {
        guard let input = input(id) else {
            preconditionFailure("layout inputs missing node \(id.raw)")
        }
        return input.style.font
    }

    func tag(_ id: NodeID) -> String? {
        return input(id)?.content.tag
    }

    func attributes(_ id: NodeID) -> [String: String] {
        return input(id)?.content.attributes ?? [:]
    }

    func text(_ id: NodeID) -> String? {
        return input(id)?.content.text
    }

    func children(_ id: NodeID) -> [NodeID] {
        let all: [NodeID] = allChildren(id)
        guard all.contains(where: { isDisplayNone($0) }) else { return all }
        return all.filter({ !isDisplayNone($0) })
    }

    func allChildren(_ id: NodeID) -> [NodeID] {
        guard let input: LayoutInput = input(id), !input.style.computed.layout.skipsContents(tag: input.content.tag) else { return [] }
        return input.node.children
    }

    func isDisplayNone(_ id: NodeID) -> Bool {
        // CSS 2.1 §17.2: a column makes no box.
        switch input(id)?.style.computed.layout.display {
        case LayoutStyle.Display.none?: return true
        case .tablePart(let part)?: return part.isColumn
        default: return false
        }
    }

    func hasBlockChild(_ id: NodeID) -> Bool {
        return allChildren(id).contains(where: { isInFlowBlock($0) || isSplitByBlock($0) })
    }

    // MARK: - Blocks inside inline elements

    static let replacedTags: Set<String> = ["input", "button", "img", "iframe", "canvas"]

    // CSS 2.1 §9.2.1.1: an inline box that contains an in-flow block is broken around it, so
    // its children become boxes of the block that holds the inline box.
    func boxChildren(_ id: NodeID) -> [NodeID] {
        let children: [NodeID] = children(id)
        guard children.contains(where: { isSplitByBlock($0) }) else { return children }
        var boxes: [NodeID] = []
        var pending: [NodeID] = children.reversed()
        while let child: NodeID = pending.popLast() {
            if isSplitByBlock(child) {
                pending.append(contentsOf: self.children(child).reversed())
            } else {
                boxes.append(child)
            }
        }
        return boxes
    }

    func expanded(_ id: NodeID) -> [NodeID] {
        return isSplitByBlock(id) ? boxChildren(id) : [id]
    }

    func isSplitByBlock(_ id: NodeID) -> Bool {
        guard isInlineContainer(id) else { return false }
        var pending: [NodeID] = []
        var next: NodeID? = id
        while let node: NodeID = next {
            for child: NodeID in allChildren(node) {
                if isInFlowBlock(child) { return true }
                if isInlineContainer(child) { pending.append(child) }
            }
            next = pending.popLast()
        }
        return false
    }

    func isInlineContainer(_ id: NodeID) -> Bool {
        guard let tag: String = tag(id), tag != "br", !Self.replacedTags.contains(tag) else { return false }
        return style(id).layout.display == .inline
    }

    // CSS 2.1 §9.2.4: a block box that is placed in a line. A replaced element is one already.
    func isInlineBox(_ id: NodeID) -> Bool {
        guard case .inlineBox = style(id).layout.display else { return false }
        return holdsBoxes(id)
    }

    func isInFlowBlock(_ id: NodeID) -> Bool {
        let layout: LayoutStyle = style(id).layout
        return layout.display.isBlockLevel && layout.position.floating.side == .none && layout.position.kind != .absolute
    }

    // CSS Grid 1 §6.1: a replaced element does not generate a grid container box.
    func isGridContainer(_ id: NodeID) -> Bool {
        return style(id).layout.display.inner == .grid && holdsBoxes(id)
    }

    func placesOwnChildren(_ id: NodeID) -> Bool {
        let display: LayoutStyle.Display = style(id).layout.display.inner
        guard display == .flex || display == .grid || display.isTableBox else { return false }
        return holdsBoxes(id)
    }

    private func holdsBoxes(_ id: NodeID) -> Bool {
        return tag(id).map({ !Self.replacedTags.contains($0) }) ?? false
    }

    func isTableBox(_ id: NodeID) -> Bool {
        return style(id).layout.display.isTableBox && holdsBoxes(id)
    }

    // CSS Flexbox 1 §3: Saka treats a replaced element with "display: flex" as a block.
    func isFlexContainer(_ id: NodeID) -> Bool {
        return style(id).layout.display.inner == .flex && holdsBoxes(id)
    }

    func isFlexColumn(_ id: NodeID) -> Bool {
        return style(id).layout.items.flex.flow.direction.isColumn
    }

    func isFloat(_ id: NodeID) -> Bool {
        let layout: LayoutStyle = style(id).layout
        return layout.display != .none && layout.position.floating.side != .none
    }

    func isAbsolute(_ id: NodeID) -> Bool {
        let layout: LayoutStyle = style(id).layout
        return layout.display.isBlockLevel && layout.position.kind == .absolute
    }

    // CSS 2.1 §9.3.2: a box is positioned when its position is not "static".
    func isPositioned(_ id: NodeID) -> Bool {
        switch style(id).layout.position.kind {
        case .relative, .absolute, .fixed, .sticky: return true
        case .staticFlow, .other: return false
        }
    }

    func hasTransform(_ id: NodeID) -> Bool {
        return style(id).visual.effects.translation != nil
    }

    // CSS 2.1 §9.3: floats and absolutely positioned boxes are out of the flow.
    func isOutOfFlow(_ id: NodeID) -> Bool {
        return isFloat(id) || isAbsolute(id)
    }

    func canJoinRun(_ id: NodeID) -> Bool {
        return !style(id).layout.display.isBlockLevel || isOutOfFlow(id)
    }

    func parent(_ id: NodeID) -> NodeID? {
        return input(id)?.node.parent
    }

    func styleChanges(_ id: NodeID) -> StylePropertySet {
        return styleChanges[id] ?? []
    }

    func isChecked(_ id: NodeID) -> Bool {
        return input(id)?.content.isChecked ?? false
    }

    func revision(_ id: NodeID) -> UInt64 {
        return input(id)?.style.revision ?? 0
    }

    func isFocused(_ id: NodeID) -> Bool {
        return input(id)?.node.isFocused ?? false
    }

    func isFocusVisible(_ id: NodeID) -> Bool {
        return input(id)?.node.isFocusVisible ?? false
    }

    func forcedColors(_ id: NodeID) -> Bool {
        return input(id)?.media.forcedColors ?? false
    }

    func image(_ id: NodeID) -> (any BrowserImage)? {
        return input(id)?.media.image
    }

    func inheritedStyleOwner(_ id: NodeID) -> NodeID {
        if input(id)?.content.text != nil, let parent = parent(id) {
            return parent
        }
        return id
    }
}

// MARK: - LayoutInput

final class LayoutInput {
    let node: LayoutInputNode
    let content: LayoutInputContent
    let style: LayoutInputStyle
    let media: LayoutInputMedia

    init(
        node: LayoutInputNode,
        content: LayoutInputContent,
        style: LayoutInputStyle,
        media: LayoutInputMedia
    ) {
        self.node = node
        self.content = content
        self.style = style
        self.media = media
    }

    func restyled(_ style: LayoutInputStyle, forcedColors: Bool) -> LayoutInput {
        var media: LayoutInputMedia = self.media
        media.forcedColors = forcedColors
        return LayoutInput(node: node, content: content, style: style, media: media)
    }
}

struct LayoutInputStyle {
    var shared: SharedStyle
    var font: TextStyle.Font
    var revision: UInt64
    private(set) var percentages: ResolvedPercentages? = nil

    var computed: ComputedStyle { return shared.value }

    // CSS 2.1 §8.3 and §8.4
    func resolvingPercentages(in length: CGFloat) -> LayoutInputStyle? {
        let specified: SharedStyle = percentages?.specified ?? shared
        guard specified.value.box.spacing.hasPercentages, percentages?.length != length else { return nil }
        var used: ComputedStyle = specified.value
        used.box.spacing = used.box.spacing.used(in: length)
        var style: LayoutInputStyle = self
        style.shared = SharedStyle(used)
        style.percentages = ResolvedPercentages(specified: specified, length: length)
        return style
    }
}

struct ResolvedPercentages {
    let specified: SharedStyle
    let length: CGFloat
}

struct PageLayoutInputs {
    var mode: DocumentMode = .standards
    var spacing: SpacingInputs = SpacingInputs()
}

struct SpacingInputs {
    var hasPercentages: Bool = false
    var isMeasuringContent: Bool = false
}

struct LayoutInputMedia {
    var image: (any BrowserImage)?
    var isIframe: Bool
    var isCanvas: Bool
    var forcedColors: Bool
}

struct LayoutInputNode {
    var parent: NodeID?
    var children: [NodeID]
    var isFocused: Bool
    var isFocusVisible: Bool
}

struct LayoutInputContent {
    var tag: String?
    var attributes: [String: String]
    var text: String?
    var isChecked: Bool
}
