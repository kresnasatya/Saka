import Foundation

// MARK: - BlockStyle

struct BlockStyle {
    let display: LayoutStyle.Display
    let position: LayoutStyle.Position
    let box: BlockBoxStyle
    let flags: BlockStyleFlags

    init(style: ComputedStyle, size: BoxStyle.Size, spacing: BoxStyle.Spacing) {
        let padding: EdgeInsets = spacing.padding
        self.display = style.layout.display
        self.position = style.layout.position.kind
        self.box = BlockBoxStyle(
            size: size,
            padding: EdgeInsets(
                top: max(0, padding.top),
                right: max(0, padding.right),
                bottom: max(0, padding.bottom),
                left: max(0, padding.left)
            ),
            margin: spacing.margin,
            autoMargins: spacing.autoMargins
        )
        self.flags = BlockStyleFlags(
            overflowScroll: style.layout.overflow == .scroll,
            directionRTL: style.text.direction == .rtl
        )
    }
}

// MARK: - BlockBoxStyle

struct BlockBoxStyle {
    let size: BoxStyle.Size
    let padding: EdgeInsets
    let margin: EdgeInsets
    let autoMargins: AutoMargins
}

// MARK: - BlockStyleFlags

struct BlockStyleFlags {
    let overflowScroll: Bool
    let directionRTL: Bool
}
