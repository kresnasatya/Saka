import Foundation

// MARK: - StyleText

// CSSOM §6.7.2 "Serializing CSS Values"
enum StyleText {
    private static let sides: [String] = ["top", "right", "bottom", "left"]
    private static let corners: [String] = ["top-left", "top-right", "bottom-right", "bottom-left"]

    static let longhands: [String] = (
        StyleProperty.allCases.map({ $0.cssName }).filter({ !shorthands.contains($0) })
            + sides.flatMap({ (side: String) -> [String] in ["width", "style", "color"].map({ "border-\(side)-\($0)" }) })
            + corners.map({ "border-\($0)-radius" }) + ["cursor", "overflow-x", "overflow-y", "pointer-events"]
    ).sorted()

    static let shorthands: Set<String> = Set(
        ["all", InsetDeclaration.shorthand, ListDeclaration.shorthand, "margin", "padding", "border", "border-width", "border-style", "border-color", "border-radius", "outline"] + sides.map({ "border-\($0)" })
    ).union(GridDeclaration.shorthands).union(FlexDeclaration.shorthands)

    static let writeOnly: Set<String> = ["animation", "background", "font", "transition"]

    // CSS Cascading 4 §3.2: Saka keeps the three at the end as they are written.
    static let resetByAll: [String] = longhands.filter({ $0 != "direction" }) + ["animation", "border-radius", "transition"]

    static func isKnown(_ name: String) -> Bool {
        return shorthands.contains(name) || writeOnly.contains(name) || longhands.contains(name)
    }

    // MARK: - Shorthands

    static func shorthand(_ name: String, _ read: (String) -> String?) -> String? {
        switch name {
        case "all":
            let values: [String?] = resetByAll.map(read)
            return values.allSatisfy({ $0 == values[0] }) ? values[0] : nil
        case InsetDeclaration.shorthand: return fourValues(InsetDeclaration.edges.map(read))
        case "margin", "padding": return fourValues(sides.map({ read("\(name)-\($0)") }))
        case "border-width", "border-style", "border-color":
            let edge: Substring = name.dropFirst("border-".count)
            return fourValues(sides.map({ read("border-\($0)-\(edge)") }))
        case "border-radius": return fourValues(corners.map({ read("border-\($0)-radius") }))
        case "border":
            let all: [String?] = sides.map({ shorthand("border-\($0)", read) })
            return all.allSatisfy({ $0 == all[0] }) ? all[0] : nil
        case "outline": return joined(["color", "style", "width"].map({ read("outline-\($0)") }))
        case ListDeclaration.shorthand: return joined(ListDeclaration.longhandNames.map(read))
        case "flex": return joined(FlexDeclaration.longhandNames(of: name).map(read))
        case "flex-flow": return flow(FlexDeclaration.longhandNames(of: name).compactMap(read))
        case "gap", "place-items", "place-self", "place-content":
            let values: [String] = CSSParser.longhandNames(of: name).compactMap(read)
            guard values.count == 2 else { return nil }
            return values[0] == values[1] ? values[0] : values.joined(separator: " ")
        case "grid-row", "grid-column", "grid-area": return places(GridDeclaration.longhandNames(of: name).map(read))
        case _ where shorthands.contains(name): return joined(["width", "style", "color"].map({ read("\(name)-\($0)") }))
        default: return nil
        }
    }

    private static func joined(_ values: [String?]) -> String? {
        let known: [String] = values.compactMap({ $0 })
        return known.count == values.count ? known.joined(separator: " ") : nil
    }

    // CSSOM §6.7.2: a part with its initial value is left out when the text stays the same value.
    private static func flow(_ values: [String]) -> String? {
        guard values.count == 2 else { return nil }
        if values[1] == "nowrap" { return values[0] }
        return values[0] == "row" ? values[1] : values.joined(separator: " ")
    }

    // CSS Grid 1 §8.4: an automatic line at the end may be left out.
    private static func places(_ values: [String?]) -> String? {
        var known: [String] = values.compactMap({ $0 })
        guard known.count == values.count else { return nil }
        while known.count > 1, known.last == "auto" { known.removeLast() }
        return known.joined(separator: " / ")
    }

    private static func fourValues(_ values: [String?]) -> String? {
        var known: [String] = values.compactMap({ $0 })
        guard known.count == 4 else { return nil }
        if known[3] == known[1] { known.removeLast() }
        if known.count == 3, known[2] == known[0] { known.removeLast() }
        if known.count == 2, known[1] == known[0] { known.removeLast() }
        return known.joined(separator: " ")
    }

    // MARK: - Computed values

    static func isComputed(_ name: String) -> Bool {
        return name == "overflow-x" || name == "overflow-y" || StyleProperty(cssName: name) != nil
    }

    static func value(_ name: String, in style: ComputedStyle) -> String? {
        if let side: BoxSide = BoxSide.allCases.first(where: { name.hasPrefix("border-\($0)-") && !name.hasSuffix("radius") }) {
            return border(name, style.box.decoration.border.sides[side])
        }
        if name.hasSuffix("-radius") { return radius(name, style.box.decoration.border.radii) }
        if name == "overflow-x" || name == "overflow-y" { return text(style.layout.overflow) }
        return StyleProperty(cssName: name).flatMap({ value($0, in: style) })
    }

    private static func value(_ property: StyleProperty, in style: ComputedStyle) -> String? {
        switch property {
        case .display: return text(style.layout.display)
        case .position: return text(style.layout.position.kind)
        case .float: return String(describing: style.layout.position.floating.side)
        case .clear: return String(describing: style.layout.position.floating.clear)
        case .overflow: return text(style.layout.overflow)
        case .zIndex: return style.layout.zIndex.map({ String($0) }) ?? "auto"
        case .contentVisibility: return style.layout.contentVisibility.rawValue
        case .top: return style.layout.position.insets.top.map(length) ?? "auto"
        case .right: return style.layout.position.insets.right.map(length) ?? "auto"
        case .bottom: return style.layout.position.insets.bottom.map(length) ?? "auto"
        case .left: return style.layout.position.insets.left.map(length) ?? "auto"
        case .color, .visibility, .fontFamily, .fontSize, .fontStyle, .fontWeight, .whiteSpace, .direction, .textAlign, .lineHeight, .listStyleType, .listStylePosition: return value(property, in: style.text)
        case .backgroundColor, .backgroundImage, .backgroundSize, .imageRendering, .objectFit, .opacity, .mixBlendMode, .transform, .filter:
            return value(property, in: style.visual)
        case .gridTemplateColumns, .rowGap, .columnGap, .gridColumnStart, .gridColumnEnd, .gridRowStart, .gridRowEnd, .alignItems, .justifyItems, .alignSelf, .justifySelf,
            .flexDirection, .flexWrap, .justifyContent, .alignContent, .flexGrow, .flexShrink, .flexBasis, .order,
            .borderSpacing, .borderCollapse, .tableLayout, .verticalAlign:
            return value(property, in: style.layout.items)
        default: return value(property, in: style.box)
        }
    }

    private static func value(_ property: StyleProperty, in box: BoxStyle) -> String? {
        switch property {
        case .width: return box.size.width.map(length) ?? "auto"
        case .height: return box.size.height.map(length) ?? "auto"
        case .boxSizing: return box.size.boxSizing == .borderBox ? "border-box" : "content-box"
        case .minWidth: return box.size.constraints.minimum.width.map(length) ?? "auto"
        case .minHeight: return box.size.constraints.minimum.height.map(length) ?? "auto"
        case .maxWidth: return box.size.constraints.maximum.width.map(length) ?? "none"
        case .maxHeight: return box.size.constraints.maximum.height.map(length) ?? "none"
        case .aspectRatio: return box.size.constraints.aspectRatio.map({ "\(number($0.ratio)) / 1" }) ?? "auto"
        case .marginTop: return box.spacing.autoMargins.contains(.top) ? "auto" : length(box.spacing.margin(.top))
        case .marginRight: return box.spacing.autoMargins.contains(.right) ? "auto" : length(box.spacing.margin(.right))
        case .marginBottom: return box.spacing.autoMargins.contains(.bottom) ? "auto" : length(box.spacing.margin(.bottom))
        case .marginLeft: return box.spacing.autoMargins.contains(.left) ? "auto" : length(box.spacing.margin(.left))
        case .paddingTop: return length(box.spacing.padding(.top))
        case .paddingRight: return length(box.spacing.padding(.right))
        case .paddingBottom: return length(box.spacing.padding(.bottom))
        case .paddingLeft: return length(box.spacing.padding(.left))
        case .zoom: return number(Double(box.zoom ?? 1))
        case .outlineWidth: return px(box.decoration.outline.style == .none ? 0 : box.decoration.outline.width)
        case .outlineStyle: return text(box.decoration.outline.style)
        case .outlineColor: return color(box.decoration.outline.color ?? TextStyle.initial.color)
        default: return nil
        }
    }

    private static func value(_ property: StyleProperty, in items: ItemsStyle) -> String? {
        switch property {
        case .borderSpacing: return "\(px(items.table.spacing.across)) \(px(items.table.spacing.down))"
        case .borderCollapse: return items.table.collapses ? "collapse" : "separate"
        case .tableLayout: return items.table.isFixed ? "fixed" : "auto"
        case .verticalAlign: return (items.table.verticalAlign ?? .baseline).rawValue
        case .gridTemplateColumns: return text(items.grid.columns)
        case .rowGap: return items.gap.row.map(length) ?? "normal"
        case .columnGap: return items.gap.column.map(length) ?? "normal"
        case .gridColumnStart: return text(items.grid.place.columns.start)
        case .gridColumnEnd: return text(items.grid.place.columns.end)
        case .gridRowStart: return text(items.grid.place.rows.start)
        case .gridRowEnd: return text(items.grid.place.rows.end)
        case .alignItems: return items.alignment.alignItems.rawValue
        case .justifyItems: return items.alignment.justifyItems.rawValue
        case .alignSelf: return items.alignment.alignSelf?.rawValue ?? "auto"
        case .justifySelf: return items.alignment.justifySelf?.rawValue ?? "auto"
        case .flexDirection: return items.flex.flow.direction.rawValue
        case .flexWrap: return items.flex.flow.wrap.rawValue
        case .justifyContent: return items.flex.content.justify.rawValue
        case .alignContent: return items.flex.content.align.rawValue
        case .flexGrow: return number(Double(items.flex.flexibility.grow))
        case .flexShrink: return number(Double(items.flex.flexibility.shrink))
        case .flexBasis: return text(items.flex.flexibility.basis)
        case .order: return String(items.flex.order)
        default: return nil
        }
    }

    private static func value(_ property: StyleProperty, in style: TextStyle) -> String? {
        switch property {
        case .color: return color(style.color)
        case .visibility: return style.ink.visibility.rawValue
        case .fontFamily: return style.font.family
        case .listStyleType: return style.list.marker.rawValue
        case .listStylePosition: return style.list.position.rawValue
        case .fontSize: return px(style.font.size)
        case .fontStyle: return String(describing: style.font.style)
        case .fontWeight:
            switch style.font.weight {
            case .normal: return "400"
            case .bold: return "700"
            case .number(let value): return String(value)
            }
        case .whiteSpace:
            switch style.whiteSpace {
            case .preWrap: return "pre-wrap"
            case .preLine: return "pre-line"
            case .normal, .nowrap, .pre: return String(describing: style.whiteSpace)
            }
        case .direction: return style.direction.rawValue
        case .textAlign: return style.align.rawValue
        case .lineHeight:
            switch style.lineHeight {
            case .normal: return "normal"
            case .number(let factor): return px(factor * style.font.size)
            case .length(let height): return px(height)
            }
        default: return nil
        }
    }

    private static func value(_ property: StyleProperty, in style: VisualStyle) -> String? {
        switch property {
        case .backgroundColor: return style.background.color.map(color) ?? "rgba(0, 0, 0, 0)"
        case .backgroundImage: return style.background.image.map({ "url(\"\($0)\")" }) ?? "none"
        case .backgroundSize:
            guard case .lengths(let width, let height) = style.background.size else { return String(describing: style.background.size) }
            return [width, height].map({ $0.map(length) ?? "auto" }).joined(separator: " ")
        case .imageRendering: return style.image.rendering.rawValue
        case .objectFit: return style.image.fit == .scaleDown ? "scale-down" : String(describing: style.image.fit)
        case .opacity: return number(style.effects.opacity)
        case .mixBlendMode: return style.effects.blendMode.map({ $0 == .destinationIn ? "destination-in" : $0.rawValue }) ?? "normal"
        case .transform: return style.effects.translation.map({ "matrix(1, 0, 0, 1, \(number(Double($0.x))), \(number(Double($0.y))))" }) ?? "none"
        case .filter: return style.effects.blurRadius == 0 ? "none" : "blur(\(px(style.effects.blurRadius)))"
        default: return nil
        }
    }

    // MARK: - Borders

    // CSS Backgrounds 3 §3.3: a border without a style has the computed width 0.
    private static func border(_ name: String, _ side: BoxStyle.Decoration.Border.Side) -> String? {
        if name.hasSuffix("-width") { return px(side.usedWidth) }
        if name.hasSuffix("-style") { return text(side.style) }
        return name.hasSuffix("-color") ? color(side.color) : nil
    }

    private static func radius(_ name: String, _ radii: CornerRadii) -> String? {
        let values: [CornerRadius] = [radii.topLeft, radii.topRight, radii.bottomRight, radii.bottomLeft]
        guard let index: Int = corners.firstIndex(where: { name == "border-\($0)-radius" }) else { return nil }
        let texts: [String] = [values[index].horizontal, values[index].vertical].map({ (length: RadiusLength) -> String in
            switch length {
            case .px(let value): return px(value)
            case .percent(let value): return number(Double(value)) + "%"
            }
        })
        return texts[0] == texts[1] ? texts[0] : texts.joined(separator: " ")
    }

    // MARK: - Parts

    static func px(_ value: CGFloat) -> String {
        return number(Double(value)) + "px"
    }

    private static func length(_ length: Length) -> String {
        guard length.percent != 0 else { return px(length.px) }
        let percent: String = number(Double(length.percent)) + "%"
        guard length.px != 0 else { return percent }
        return "calc(\(percent) \(length.px < 0 ? "-" : "+") \(px(abs(length.px))))"
    }

    private static func number(_ value: Double) -> String {
        let rounded: Double = (value * 10_000).rounded() / 10_000
        return rounded == rounded.rounded() && abs(rounded) < 1e15 ? String(Int(rounded)) : String(rounded)
    }

    private static func color(_ color: BrowserColor) -> String {
        let channels: String = [color.red, color.green, color.blue].map({ String(Int(($0 * 255).rounded())) }).joined(separator: ", ")
        return color.alpha == 1 ? "rgb(\(channels))" : "rgba(\(channels), \(number(color.alpha)))"
    }

    // MARK: - Grid

    private static func text(_ line: GridStyle.Line) -> String {
        switch line {
        case .auto: return "auto"
        case .number(let number): return String(number)
        case .span(let count): return "span \(count)"
        }
    }

    private static func text(_ list: TrackList) -> String {
        guard list != .none else { return "none" }
        var parts: [String] = list.tracks.map(text)
        if let repetition: TrackList.Repetition = list.repetition {
            parts.insert("repeat(\(repetition.dropsEmpty ? "auto-fit" : "auto-fill"), \(repetition.tracks.map(text).joined(separator: " ")))", at: repetition.index)
        }
        return parts.joined(separator: " ")
    }

    private static func text(_ track: TrackSize) -> String {
        guard track != TrackSize(track.maximum) else { return text(track.maximum) }
        return "minmax(\(text(track.minimum)), \(text(track.maximum)))"
    }

    private static func text(_ breadth: TrackSize.Breadth) -> String {
        switch breadth {
        case .length(let value): return length(value)
        case .fraction(let factor): return number(Double(factor)) + "fr"
        case .auto: return "auto"
        case .minContent: return "min-content"
        case .maxContent: return "max-content"
        }
    }

    // MARK: - Flex

    private static func text(_ basis: FlexStyle.Basis) -> String {
        switch basis {
        case .auto: return "auto"
        case .content: return "content"
        case .zeroPercent: return "0%"
        case .length(let value): return length(value)
        }
    }

    // MARK: - Keywords

    private static func text(_ display: LayoutStyle.Display) -> String {
        if case .other(let value) = display { return value }
        if case .tablePart(let part) = display { return part.rawValue }
        switch display {
        case .listItem: return "list-item"
        case .inlineBox(let inside): return inside.rawValue
        default: return String(describing: display)
        }
    }

    private static func text(_ position: LayoutStyle.Position) -> String {
        if case .other(let value) = position { return value }
        return position == .staticFlow ? "static" : String(describing: position)
    }

    private static func text(_ overflow: LayoutStyle.Overflow) -> String {
        if case .other(let value) = overflow { return value }
        return String(describing: overflow)
    }

    private static func text(_ style: BoxStyle.Decoration.LineStyle) -> String {
        if case .other(let value) = style { return value }
        return String(describing: style)
    }
}
