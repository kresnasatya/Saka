import Foundation

// MARK: - BlockData

struct BlockData {
    var content: BlockContent
    var sizing: BlockSizing
    var paint: BlockPaint
    var changes: BlockChanges

    init() {
        self.content = BlockContent()
        self.sizing = BlockSizing()
        self.paint = BlockPaint()
        self.changes = BlockChanges()
    }
}

// MARK: - BlockContent

struct BlockContent {
    var extraNodes: [NodeID]
    var inlineItems: [InlineItem]
    var inlineObjects: [Int: LayoutID]
    var inlineLinePlan: InlineLinePlan?

    init() {
        self.extraNodes = []
        self.inlineItems = []
        self.inlineObjects = [:]
        self.inlineLinePlan = nil
    }
}

// MARK: - BlockSizing

struct BlockSizing {
    var contentHeight: CGFloat
    var cell: ItemCell?
    var widths: MeasuredWidths?
    var height: MeasuredHeight?

    init() {
        self.contentHeight = 0
        self.cell = nil
        self.widths = nil
        self.height = nil
    }
}

// MARK: - BlockPaint

struct BlockPaint {
    var style: BlockStyle?
    var styleRevision: UInt64
    var ink: InkExtent?

    init() {
        self.style = nil
        self.styleRevision = 0
        self.ink = nil
    }
}

// MARK: - BlockChanges

struct BlockChanges {
    var childChanges: [BlockChildChange]
    var declaredHeightChildren: [LayoutID]

    init() {
        self.childChanges = []
        self.declaredHeightChildren = []
    }
}

// MARK: - BlockChildChange

enum BlockChildChange {
    case append([NodeID])
    case insert([NodeID], before: NodeID)
}
