import Foundation

// MARK: - PaintScene

struct PaintScene {
    var frames: [PaintFrame]
}

// MARK: - PaintFrame

struct PaintFrame {
    let document: DocumentID
    var nodes: [PaintNode]
    var epoch: UInt
    var revisions: [UInt64]
}

// MARK: - PaintNode

struct PaintNode {
    var geometry: PaintGeometry
    var surface: PaintSurface
    var content: PaintContent
    var links: PaintLinks
}

struct PaintGeometry {
    var rect: Rect
    var frame: Rect
    var zoom: CGFloat
    var border: EdgeInsets

    var paddingBox: Rect { rect.inset(by: border) }
}

struct PaintSurface {
    var shared: SharedStyle
    var font: BrowserFont
    var effects: PaintEffects
    var state: PaintState

    var style: ComputedStyle { return shared.value }
}

struct PaintEffects {
    var style: PaintEffectStyle?
    var animatedTransform: Bool

    // CSS Transforms 1 §2: a transform also applies to everything inside the element. Saka does not paint a
    // moving element again on its way, so it paints all of the contents.
    func windowInside(_ window: PaintWindow) -> PaintWindow {
        guard !animatedTransform else { return .full }
        return window.scrolled(by: -(style?.translation?.y ?? 0))
    }
}

struct PaintState {
    var forcedColors: Bool
    var isFocusVisible: Bool
    var isFocused: Bool
}

enum PaintContent {
    case document
    case block(PaintBlock)
    case line(PaintLine)
    case text(PaintText)
    case embed(PaintEmbed)
}

struct PaintBlock {
    var shouldPaint: Bool
    var scrollOffset: CGFloat
    var extras: PaintBlockExtras
}

struct PaintBlockExtras {
    var backgroundImage: (any BrowserImage)?
    var trailing: [DisplayOp]
}

struct PaintLine {
    var canCache: Bool
    var generation: UInt
    var decorations: [DisplayOp]
    var inlineText: [PaintInlineText]
}

struct PaintInlineText {
    var string: String
    var font: BrowserFont
    var color: BrowserColor
    var rect: Rect
}

struct PaintText {
    var string: String
    var width: CGFloat
    var top: CGFloat
    var color: BrowserColor
}

enum PaintEmbed {
    case image(PaintImage)
    case input(PaintInput)
    case button
    case iframe(PaintIframe)
    case canvas(PaintCanvas)
}

struct PaintImage {
    var image: (any BrowserImage)?
    var height: CGFloat
}

struct PaintInput {
    var text: String
    var toggle: ToggleKind?
    var isChecked: Bool
}

struct PaintIframe {
    var frame: Int?
    var inner: Rect
    var scroll: CGFloat
    var bar: DisplayOp?

    func windowInside(_ window: PaintWindow) -> PaintWindow {
        return window.scrolled(by: scroll - inner.top)
    }
}

struct PaintCanvas {
    var image: (any BrowserImage)?
    var revision: UInt64
}

struct PaintLinks {
    var id: LayoutID
    var dom: NodeID
    var parent: Int?
    var children: [Int]
}
