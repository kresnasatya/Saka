// MARK: - ComputedStyle

struct ComputedStyle: Hashable {
    var layout: LayoutStyle
    var box: BoxStyle
    var text: TextStyle
    var visual: VisualStyle

    static let initial: ComputedStyle = ComputedStyle(
        layout: .initial,
        box: .initial,
        text: .initial,
        visual: .initial
    )

    static func inheriting(from parent: ComputedStyle?) -> ComputedStyle {
        var style: ComputedStyle = .initial
        if let parent {
            style.text = parent.text
        }
        return style
    }

    static func inheritingText(from parent: ComputedStyle?) -> TextStyle {
        return parent?.text ?? .initial
    }
}

// MARK: - Diff

extension ComputedStyle {
    func matches(_ other: ComputedStyle, for property: StyleProperty) -> Bool {
        switch property {
        case .display: return layout.display == other.layout.display && layout.position.wasInline == other.layout.position.wasInline
        case .position: return layout.position.kind == other.layout.position.kind
        case .float: return layout.position.floating.side == other.layout.position.floating.side
        case .clear: return layout.position.floating.clear == other.layout.position.floating.clear
        case .overflow: return layout.overflow == other.layout.overflow
        case .zIndex: return layout.zIndex == other.layout.zIndex
        case .contentVisibility: return layout.contentVisibility == other.layout.contentVisibility
        case .gridTemplateColumns, .rowGap, .columnGap, .gridColumnStart, .gridColumnEnd, .gridRowStart, .gridRowEnd,
            .alignItems, .justifyItems, .alignSelf, .justifySelf,
            .flexDirection, .flexWrap, .justifyContent, .alignContent, .flexGrow, .flexShrink, .flexBasis, .order,
            .borderSpacing, .borderCollapse, .tableLayout, .verticalAlign:
            return layout.arrangement.sharesItems(with: other.layout.arrangement) || layout.items.matches(other.layout.items, for: property)
        case .width: return box.size.width == other.box.size.width
        case .height: return box.size.height == other.box.size.height
        case .boxSizing: return box.size.boxSizing == other.box.size.boxSizing
        case .minWidth: return box.size.constraints.minimum.width == other.box.size.constraints.minimum.width
        case .minHeight: return box.size.constraints.minimum.height == other.box.size.constraints.minimum.height
        case .maxWidth: return box.size.constraints.maximum.width == other.box.size.constraints.maximum.width
        case .maxHeight: return box.size.constraints.maximum.height == other.box.size.constraints.maximum.height
        case .aspectRatio: return box.size.constraints.aspectRatio == other.box.size.constraints.aspectRatio
        case .marginTop: return box.spacing.margin(.top) == other.box.spacing.margin(.top) && box.spacing.autoMargins.contains(.top) == other.box.spacing.autoMargins.contains(.top)
        case .marginRight: return box.spacing.margin(.right) == other.box.spacing.margin(.right) && box.spacing.autoMargins.contains(.right) == other.box.spacing.autoMargins.contains(.right)
        case .marginBottom: return box.spacing.margin(.bottom) == other.box.spacing.margin(.bottom) && box.spacing.autoMargins.contains(.bottom) == other.box.spacing.autoMargins.contains(.bottom)
        case .marginLeft: return box.spacing.margin(.left) == other.box.spacing.margin(.left) && box.spacing.autoMargins.contains(.left) == other.box.spacing.autoMargins.contains(.left)
        case .paddingTop: return box.spacing.padding(.top) == other.box.spacing.padding(.top)
        case .paddingRight: return box.spacing.padding(.right) == other.box.spacing.padding(.right)
        case .paddingBottom: return box.spacing.padding(.bottom) == other.box.spacing.padding(.bottom)
        case .paddingLeft: return box.spacing.padding(.left) == other.box.spacing.padding(.left)
        case .top: return layout.position.insets.top == other.layout.position.insets.top
        case .right: return layout.position.insets.right == other.layout.position.insets.right
        case .bottom: return layout.position.insets.bottom == other.layout.position.insets.bottom
        case .left: return layout.position.insets.left == other.layout.position.insets.left
        case .zoom: return box.zoom == other.box.zoom
        case .borderWidth: return box.decoration.border.sides.same(\.width, as: other.box.decoration.border.sides)
        case .borderStyle: return box.decoration.border.sides.same(\.style, as: other.box.decoration.border.sides)
        case .borderColor: return box.decoration.border.sides.same(\.color, as: other.box.decoration.border.sides)
        case .borderRadius: return box.decoration.border.radii == other.box.decoration.border.radii
        case .outlineWidth: return box.decoration.outline.width == other.box.decoration.outline.width
        case .outlineStyle: return box.decoration.outline.style == other.box.decoration.outline.style
        case .outlineColor: return box.decoration.outline.color == other.box.decoration.outline.color
        case .color: return text.color == other.text.color
        case .visibility: return text.ink.visibility == other.text.ink.visibility
        case .fontFamily: return text.font.family == other.text.font.family
        case .fontSize: return text.font.size == other.text.font.size
        case .fontStyle: return text.font.style == other.text.font.style
        case .fontWeight: return text.font.weight == other.text.font.weight
        case .whiteSpace: return text.whiteSpace == other.text.whiteSpace
        case .direction: return text.direction == other.text.direction
        case .textAlign: return text.align == other.text.align
        case .lineHeight: return text.lineHeight == other.text.lineHeight
        case .listStyleType: return text.list.marker == other.text.list.marker
        case .listStylePosition: return text.list.position == other.text.list.position
        case .backgroundColor: return visual.background.color == other.visual.background.color
        case .backgroundImage: return visual.background.image == other.visual.background.image
        case .backgroundSize: return visual.background.size == other.visual.background.size
        case .imageRendering: return visual.image.rendering == other.visual.image.rendering
        case .objectFit: return visual.image.fit == other.visual.image.fit
        case .opacity: return visual.effects.opacity == other.visual.effects.opacity
        case .mixBlendMode: return visual.effects.blendMode == other.visual.effects.blendMode
        case .transform: return visual.effects.translation == other.visual.effects.translation
        case .filter: return visual.effects.blurRadius == other.visual.effects.blurRadius
        }
    }

    func changed(from old: ComputedStyle) -> StylePropertySet {
        var changed: StylePropertySet = []
        for property in StyleProperty.allCases where !old.matches(self, for: property) {
            changed.insert(property)
        }
        return changed
    }
}

// MARK: - Paint order

extension ComputedStyle {
    // CSS 2.1 Appendix E.2: positioned boxes with "z-index: auto" or 0 come after the boxes in the flow.
    // CSS Transforms 1 §2 and CSS Color 3 §3.2: so do boxes with a transform or an opacity below 1.
    var paintLevel: PaintLevel {
        if layout.position.kind != .staticFlow { return PaintLevel(zIndex: layout.zIndex ?? 0, isRaised: true) }
        return PaintLevel(zIndex: 0, isRaised: visual.effects.translation != nil || visual.effects.opacity < 1)
    }
}

// MARK: - Animation bridge

extension ComputedStyle {
    func value(for property: StyleProperty) -> AnimatedValue? {
        switch property {
        case .opacity: return .number(visual.effects.opacity)
        case .width: return box.size.width?.fixed.map(AnimatedValue.length)
        case .height: return box.size.height?.fixed.map(AnimatedValue.length)
        case .backgroundColor:
            return visual.background.color.map(AnimatedValue.color)
        case .transform:
            return visual.effects.translation.map(AnimatedValue.transform)
        default:
            return nil
        }
    }

    @discardableResult
    mutating func set(_ value: AnimatedValue, for property: StyleProperty) -> Bool {
        let before: ComputedStyle = self
        switch (property, value) {
        case (.opacity, .number(let v)): visual.effects.opacity = v
        case (.width, .length(let v)): box.size.width = .px(v)
        case (.height, .length(let v)): box.size.height = .px(v)
        case (.fontSize, .length(let v)): text.font.size = v
        case (.backgroundColor, .color(let c)): visual.background.color = c
        case (.transform, .transform(let p)): visual.effects.translation = p
        default: return false
        }
        return !matches(before, for: property)
    }
}

// MARK: - Hashing

extension ComputedStyle {
    func hash(into hasher: inout Hasher) {
        hasher.combine(layout.display)
        hasher.combine(box.size.width)
        hasher.combine(box.size.height)
        hasher.combine(box.spacing)
        hasher.combine(text.color)
        hasher.combine(text.font.size)
        hasher.combine(text.font.weight)
        hasher.combine(visual.background.color)
    }
}
