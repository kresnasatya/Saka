import Foundation

// MARK: - ComputedStyleParser

enum ComputedStyleParser {
    private static let radiusKeys: [String] = [
        "border-radius",
        "border-top-left-radius",
        "border-top-right-radius",
        "border-bottom-right-radius",
        "border-bottom-left-radius",
    ]

    private static let borderKeys: [(width: String, style: String, color: String)] = [
        ("border-top-width", "border-top-style", "border-top-color"),
        ("border-right-width", "border-right-style", "border-right-color"),
        ("border-bottom-width", "border-bottom-style", "border-bottom-color"),
        ("border-left-width", "border-left-style", "border-left-color"),
    ]

    static func parse(
        _ css: [String: String],
        parent: ComputedStyle?,
        document: DocumentMetrics
    ) -> (style: ComputedStyle, unknown: [String: String]) {
        var unknown: [String: String] = css
        func take(_ key: String) -> String? {
            return unknown.removeValue(forKey: key)
        }

        var style: ComputedStyle = ComputedStyle.inheriting(from: parent)

        // MARK: - Text
        if let raw = take("color") {
            style.text.color = BrowserColor.parse(raw) ?? BrowserColor(red: 0, green: 0, blue: 0)
        }
        if let visibility: TextStyle.Visibility = take("visibility").flatMap({ TextStyle.Visibility(rawValue: $0.lowercased()) }) {
            style.text.ink.visibility = visibility
        }
        if let raw = take("font-family") {
            style.text.font.family = raw
        }
        if let raw = take("font-size"), let size = fontSize(raw, parent: parent, document: document) {
            style.text.font.size = size
        }
        if let height: LineHeight = take("line-height").flatMap({ LineHeight(css: $0, units: RelativeLengths(font: style.text.font, document: document)) }) {
            style.text.lineHeight = height
        }
        if let raw = take("font-style") {
            style.text.font.style = TextStyle.Style(css: raw)
        }
        if let raw = take("font-weight") {
            style.text.font.weight = TextStyle.Weight(css: raw)
        }
        if let raw = take("white-space") {
            style.text.whiteSpace = WhiteSpaceMode(cssValue: raw)
        }
        if let raw = take("direction") {
            style.text.direction = TextDirection(cssValue: raw)
        }
        if let align: TextAlign = take("text-align").flatMap({ TextAlign(rawValue: $0.lowercased()) }) {
            style.text.align = align
        }
        if let marker: ListStyle.Marker = take("list-style-type").flatMap({ ListStyle.Marker(rawValue: $0) }) {
            style.text.list.marker = marker
        }
        if let position: ListStyle.Position = take("list-style-position").flatMap({ ListStyle.Position(rawValue: $0) }) {
            style.text.list.position = position
        }
        var lengthDocument: DocumentMetrics = document
        if parent == nil {
            lengthDocument.rootFontSize = style.text.font.size
        }
        let units: RelativeLengths = RelativeLengths(font: style.text.font, document: lengthDocument, lineHeight: style.text.lineHeight)

        // MARK: - Layout
        let display: String? = take("display")
        let positionKind: LayoutStyle.Position = LayoutStyle.Position(css: take("position"))
        // CSS 2.1 §9.7: an absolutely positioned box is block-level whatever its display said.
        let usedDisplay: String? = positionKind == .absolute ? LayoutStyle.Display.blockified(display) : display
        style.layout.display = LayoutStyle.Display(css: usedDisplay)
        style.layout.position = LayoutStyle.Positioning(
            kind: positionKind,
            insets: Insets(
                top: take("top").flatMap(units.signedLength),
                right: take("right").flatMap(units.signedLength),
                bottom: take("bottom").flatMap(units.signedLength),
                left: take("left").flatMap(units.signedLength)
            ),
            wasInline: usedDisplay != display,
            floating: LayoutStyle.Floating(
                side: LayoutStyle.FloatSide(css: take("float")),
                clear: LayoutStyle.ClearSide(css: take("clear"))
            )
        )
        // CSS 2.1 §9.7: an absolutely positioned box does not float, and a
        // floated box is block-level whatever its display said.
        if positionKind == .absolute || positionKind == .fixed {
            style.layout.position.floating.side = .none
        } else if style.layout.position.floating.side != .none, style.layout.display != .none {
            let inner: LayoutStyle.Display = style.layout.display.inner
            style.layout.display = [.grid, .flex, .table].contains(inner) ? inner : .block
        }
        style.layout.overflow = LayoutStyle.Overflow(css: take("overflow"))
        style.layout.zIndex = take("z-index").flatMap({ Int($0) })
        style.layout.contentVisibility = take("content-visibility").flatMap({ ContentVisibility(rawValue: $0.lowercased()) }) ?? .visible
        if css.keys.contains(where: { GridDeclaration.isGridName($0) || FlexDeclaration.isFlexName($0) || TableDeclaration.names.contains($0) }) {
            style.layout.items = itemsStyle(take, units: units)
        }

        // MARK: - Box
        style.box.size.width = units.length(take("width"))
        style.box.size.height = units.length(take("height"))
        style.box.size.boxSizing = BoxSizing(css: take("box-sizing"))
        style.box.size.constraints.limits = BoxStyle.Size.Limits(
            minimum: BoxStyle.Size.Limit(width: units.length(take("min-width")), height: units.length(take("min-height"))),
            maximum: BoxStyle.Size.Limit(width: units.length(take("max-width")), height: units.length(take("max-height")))
        )
        style.box.size.constraints.aspectRatio = AspectRatio(css: take("aspect-ratio"))
        func margin(_ name: String, _ side: AutoMargins) -> Length {
            guard let raw: String = take(name) else { return .px(0) }
            if let length: Length = units.signedLength(raw) { return length }
            if raw.lowercased() == "auto" { style.box.spacing.autoMargins.insert(side) }
            return .px(0)
        }
        func padding(_ name: String) -> Length {
            return take(name).flatMap({ units.positiveLength($0) }) ?? .px(0)
        }
        let margins: [Length] = [margin("margin-top", .top), margin("margin-right", .right), margin("margin-bottom", .bottom), margin("margin-left", .left)]
        let paddings: [Length] = [padding("padding-top"), padding("padding-right"), padding("padding-bottom"), padding("padding-left")]
        func edges(_ lengths: [Length], _ part: KeyPath<Length, CGFloat>) -> EdgeInsets {
            return EdgeInsets(top: lengths[0][keyPath: part], right: lengths[1][keyPath: part], bottom: lengths[2][keyPath: part], left: lengths[3][keyPath: part])
        }
        style.box.spacing.margin = edges(margins, \.px)
        style.box.spacing.padding = edges(paddings, \.px)
        if (margins + paddings).contains(where: { $0.percent != 0 }) {
            style.box.spacing.percentages = SpacingPercentages(margin: edges(margins, \.percent), padding: edges(paddings, \.percent))
        }
        style.box.zoom = zoomFactor(take("zoom"))

        style.box.decoration.border.sides = BoxStyle.Decoration.Border.Sides(
            top: borderSide(borderKeys[0], take: take),
            right: borderSide(borderKeys[1], take: take),
            bottom: borderSide(borderKeys[2], take: take),
            left: borderSide(borderKeys[3], take: take)
        )
        style.box.decoration.border.radii = CSSValueParser.cornerRadii(css) ?? .zero
        for key in radiusKeys {
            unknown.removeValue(forKey: key)
        }

        // CSS 2.1 §17.5.2 and §17.6.1: rows and groups of rows have no padding, and only a caption has a margin.
        if case .tablePart(let part) = style.layout.display, part != .caption {
            let old: BoxStyle.Spacing = style.box.spacing
            style.box.spacing = .initial
            if part == .cell {
                style.box.spacing.padding = old.padding
                style.box.spacing.percentages = SpacingPercentages(margin: .zero, padding: old.percentages.padding)
            }
        }

        let outlineWidth: String? = take("outline-width")
        style.box.decoration.outline.width = outlineWidth == nil
            ? 3
            : CSSValueParser.outlineWidth(outlineWidth!) ?? 0
        style.box.decoration.outline.style = BoxStyle.Decoration.LineStyle(css: take("outline-style"))
        if let raw = take("outline-color") {
            style.box.decoration.outline.color = BrowserColor.parse(raw)
        }

        // MARK: - Visual
        if let raw = take("background-color"), raw.lowercased() != "transparent" {
            style.visual.background.color = BrowserColor.parse(raw)
        }
        if let raw = take("background-image"), raw.lowercased() != "none" {
            style.visual.background.image = CSSValueParser.backgroundImageURL(raw)
        }
        if let raw = take("background-size") {
            style.visual.background.size = BackgroundSizeSpec(css: raw) ?? .auto
        }
        if let raw = take("image-rendering") {
            style.visual.image.rendering = ImageRendering(css: raw)
        }
        if let raw = take("object-fit") {
            style.visual.image.fit = ObjectFitKind(css: raw)
        }
        if let raw = take("opacity") {
            style.visual.effects.opacity = Double(raw) ?? 1
        }
        style.visual.effects.blendMode = browserBlendMode(take("mix-blend-mode"))
        if let raw = take("filter") {
            style.visual.effects.blurRadius = CSSValueParser.blur(raw)
        }
        if let raw = take("transform") {
            style.visual.effects.translation = CSSValueParser.transform(raw)
        }

        return (style, unknown)
    }

    static func parseText(
        _ css: [String: String],
        parent: ComputedStyle?,
        document: DocumentMetrics
    ) -> TextStyle {
        var text: TextStyle = parent?.text ?? .initial
        if let raw = css["color"] {
            text.color = BrowserColor.parse(raw) ?? BrowserColor(red: 0, green: 0, blue: 0)
        }
        if let visibility: TextStyle.Visibility = css["visibility"].flatMap({ TextStyle.Visibility(rawValue: $0.lowercased()) }) {
            text.ink.visibility = visibility
        }
        if let raw = css["font-family"] {
            text.font.family = raw
        }
        if let raw = css["font-size"], let size = fontSize(raw, parent: parent, document: document) {
            text.font.size = size
        }
        if let height: LineHeight = css["line-height"].flatMap({ LineHeight(css: $0, units: RelativeLengths(font: text.font, document: document)) }) {
            text.lineHeight = height
        }
        if let raw = css["font-style"] {
            text.font.style = TextStyle.Style(css: raw)
        }
        if let raw = css["font-weight"] {
            text.font.weight = TextStyle.Weight(css: raw)
        }
        if let raw = css["white-space"] {
            text.whiteSpace = WhiteSpaceMode(cssValue: raw)
        }
        if let raw = css["direction"] {
            text.direction = TextDirection(cssValue: raw)
        }
        if let align: TextAlign = css["text-align"].flatMap({ TextAlign(rawValue: $0.lowercased()) }) {
            text.align = align
        }
        if let marker: ListStyle.Marker = css["list-style-type"].flatMap({ ListStyle.Marker(rawValue: $0) }) {
            text.list.marker = marker
        }
        if let position: ListStyle.Position = css["list-style-position"].flatMap({ ListStyle.Position(rawValue: $0) }) {
            text.list.position = position
        }
        return text
    }

    // MARK: - Grids and their items

    private static func itemsStyle(_ take: (String) -> String?, units: RelativeLengths) -> ItemsStyle {
        func line(_ name: String) -> GridStyle.Line {
            return take(name).flatMap({ GridDeclaration.line($0) }) ?? .auto
        }
        func gap(_ name: String) -> Length? {
            return take(name).flatMap({ units.positiveLength(GridValueScanner.normalized($0)) })
        }
        func alignment(_ name: String) -> ItemAlignment? {
            return take(name).flatMap({ GridDeclaration.alignment(GridValueScanner.normalized($0), for: name) })
        }
        func content(_ name: String) -> ContentAlignment {
            return take(name).flatMap({ FlexDeclaration.content(GridValueScanner.normalized($0), for: name) }) ?? .normal
        }
        func factor(_ name: String) -> CGFloat? {
            return take(name).flatMap({ FlexDeclaration.factor(GridValueScanner.normalized($0)) })
        }
        return ItemsStyle(
            gap: ItemsStyle.Gap(row: gap("row-gap"), column: gap("column-gap")),
            alignment: ItemsStyle.Alignment(
                alignItems: alignment("align-items") ?? .normal,
                justifyItems: alignment("justify-items") ?? .normal,
                alignSelf: alignment("align-self"),
                justifySelf: alignment("justify-self")
            ),
            grid: GridStyle(
                columns: take("grid-template-columns").flatMap({ TrackListParser(units: units).parse($0) }) ?? .none,
                place: GridStyle.Place(
                    columns: GridStyle.Lines(start: line("grid-column-start"), end: line("grid-column-end")),
                    rows: GridStyle.Lines(start: line("grid-row-start"), end: line("grid-row-end"))
                )
            ),
            flex: FlexStyle(
                flow: FlexStyle.Flow(
                    direction: take("flex-direction").flatMap({ FlexStyle.Direction(rawValue: GridValueScanner.normalized($0)) }) ?? .row,
                    wrap: take("flex-wrap").flatMap({ FlexStyle.Wrap(rawValue: GridValueScanner.normalized($0)) }) ?? .nowrap
                ),
                content: FlexStyle.Content(justify: content("justify-content"), align: content("align-content")),
                flexibility: FlexStyle.Flexibility(
                    grow: factor("flex-grow") ?? 0,
                    shrink: factor("flex-shrink") ?? 1,
                    basis: take("flex-basis").flatMap({ FlexDeclaration.basis(GridValueScanner.normalized($0), units: units) }) ?? .auto
                ),
                order: take("order").flatMap({ FlexDeclaration.order(GridValueScanner.normalized($0)) }) ?? 0
            ),
            table: TableStyle(
                spacing: take("border-spacing").flatMap({ TableDeclaration.spacing(GridValueScanner.normalized($0), units: units) }) ?? TableStyle.initial.spacing,
                collapses: take("border-collapse").map({ GridValueScanner.normalized($0) }) == "collapse",
                isFixed: take("table-layout").map({ GridValueScanner.normalized($0) }) == "fixed",
                verticalAlign: take("vertical-align").map({ TableStyle.VerticalAlign(rawValue: GridValueScanner.normalized($0)) ?? .baseline })
            )
        )
    }

    // MARK: - Value helpers

    private static func fontSize(
        _ raw: String,
        parent: ComputedStyle?,
        document: DocumentMetrics
    ) -> CGFloat? {
        let base: TextStyle.Font = parent?.text.font ?? TextStyle.initial.font
        if raw.hasSuffix("%"), let value = Double(raw.dropLast()) {
            return base.size * CGFloat(value) / 100
        }
        // CSS Values 4 §6.1.1: inside a font-* property, em, ex, and ch resolve
        // against the parent element's font, and rem is the root element's em,
        // so the root element's own font-size resolves rem against the initial
        // font-size.
        var fontDocument: DocumentMetrics = document
        if parent == nil {
            fontDocument.rootFontSize = TextStyle.initial.font.size
        }
        let units: RelativeLengths = RelativeLengths(font: base, document: fontDocument)
        guard CalcExpression.isCalc(raw) else { return units.px(raw) }
        // CSS Fonts 4 §2.5: a percentage is of the parent element's font size.
        // CSS Values 4 §10.12: a result outside the allowed range is clamped to it.
        guard let length: Length = units.signedLength(raw) else { return nil }
        return max(0, length.px + base.size * length.percent / 100)
    }

    private static func borderSide(
        _ keys: (width: String, style: String, color: String),
        take: (String) -> String?
    ) -> BoxStyle.Decoration.Border.Side {
        var side: BoxStyle.Decoration.Border.Side = .initial
        if let raw = take(keys.width) {
            side.width = CSSValueParser.outlineWidth(raw) ?? 0
        }
        side.style = BoxStyle.Decoration.LineStyle(css: take(keys.style))
        if let raw = take(keys.color) {
            side.color = BrowserColor.parse(raw) ?? BrowserColor(red: 0, green: 0, blue: 0)
        }
        return side
    }

    private static func zoomFactor(_ raw: String?) -> CGFloat? {
        guard let raw else { return nil }
        let trimmed: String = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.hasSuffix("%"), let value = Double(trimmed.dropLast()) {
            return CGFloat(value / 100)
        }
        guard let value = Double(trimmed) else { return nil }
        return CGFloat(value)
    }
}
