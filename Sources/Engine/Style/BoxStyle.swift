import Foundation

// MARK: - BoxStyle

struct BoxStyle: Hashable {
    var size: Size
    var spacing: Spacing
    var decoration: Decoration
    var zoom: CGFloat?

    var paddingAndBorder: EdgeInsets {
        return spacing.padding + decoration.border.usedWidths
    }

    // CSS 2.1 §8.3: the top and bottom margins of an inline box have no effect.
    var hasInlineEdges: Bool {
        return paddingAndBorder != .zero || spacing.margin.left != 0 || spacing.margin.right != 0
    }

    var outerEdges: EdgeInsets {
        return spacing.margin + paddingAndBorder
    }

    static let initial: BoxStyle = BoxStyle(
        size: Size(
            width: nil,
            height: nil,
            boxSizing: .contentBox,
            constraints: Size.Constraints(aspectRatio: nil)
        ),
        spacing: .initial,
        decoration: Decoration(
            border: Decoration.Border(sides: .initial, radii: .zero),
            outline: Decoration.Outline(width: 3, color: nil, style: .none)
        ),
        zoom: nil
    )
}

// MARK: - Size

extension BoxStyle {
    struct Size: Hashable {
        var width: Length?
        var height: Length?
        var boxSizing: BoxSizing
        var constraints: Constraints

        struct Constraints: Hashable {
            var aspectRatio: AspectRatio?
            private var sharedLimits: SharedLimits?

            init(aspectRatio: AspectRatio?) {
                self.aspectRatio = aspectRatio
            }

            var limits: Limits {
                get { return sharedLimits?.value ?? .none }
                set { sharedLimits = newValue == .none ? nil : SharedLimits(newValue) }
            }

            var minimum: Limit { limits.minimum }
            var maximum: Limit { limits.maximum }
        }

        struct Limits: Hashable {
            var minimum: Limit
            var maximum: Limit

            static let none: Limits = Limits(minimum: .none, maximum: .none)
        }

        struct Limit: Hashable {
            var width: Length?
            var height: Length?

            static let none: Limit = Limit(width: nil, height: nil)
        }
    }
}

// MARK: - Spacing

extension BoxStyle {
    struct Spacing: Hashable {
        var margin: EdgeInsets
        var autoMargins: AutoMargins
        var padding: EdgeInsets
        private var sharedPercentages: SharedSpacingPercentages?

        static let initial: Spacing = Spacing(margin: .zero, autoMargins: [], padding: .zero)

        init(margin: EdgeInsets, autoMargins: AutoMargins, padding: EdgeInsets) {
            self.margin = margin
            self.autoMargins = autoMargins
            self.padding = padding
        }

        var hasPercentages: Bool { sharedPercentages != nil }

        var percentages: SpacingPercentages {
            get { return sharedPercentages?.value ?? .none }
            set { sharedPercentages = newValue == .none ? nil : SharedSpacingPercentages(newValue) }
        }

        func used(in length: CGFloat) -> Spacing {
            let shares: SpacingPercentages = percentages
            let padding: EdgeInsets = padding + shares.padding.scaled(by: length / 100)
            return Spacing(
                margin: margin + shares.margin.scaled(by: length / 100),
                autoMargins: autoMargins,
                padding: EdgeInsets(top: max(0, padding.top), right: max(0, padding.right), bottom: max(0, padding.bottom), left: max(0, padding.left))
            )
        }

        func margin(_ side: BoxSide) -> Length {
            return Length(px: margin[side], percent: percentages.margin[side])
        }

        func padding(_ side: BoxSide) -> Length {
            return Length(px: padding[side], percent: percentages.padding[side])
        }
    }
}

// MARK: - Decoration

extension BoxStyle {
    struct Decoration: Hashable {
        var border: Border
        var outline: Outline

        struct Border: Hashable {
            var sides: Sides
            var radii: CornerRadii

            var usedWidths: EdgeInsets {
                return EdgeInsets(
                    top: sides.top.usedWidth,
                    right: sides.right.usedWidth,
                    bottom: sides.bottom.usedWidth,
                    left: sides.left.usedWidth
                )
            }

            struct Sides: Hashable {
                var top: Side
                var right: Side
                var bottom: Side
                var left: Side

                static let initial: Sides = Sides(
                    top: .initial,
                    right: .initial,
                    bottom: .initial,
                    left: .initial
                )

                func same<Value: Equatable>(_ part: KeyPath<Side, Value>, as other: Sides) -> Bool {
                    return top[keyPath: part] == other.top[keyPath: part]
                        && right[keyPath: part] == other.right[keyPath: part]
                        && bottom[keyPath: part] == other.bottom[keyPath: part]
                        && left[keyPath: part] == other.left[keyPath: part]
                }

                subscript(side: BoxSide) -> Side {
                    switch side {
                    case .top: return top
                    case .right: return right
                    case .bottom: return bottom
                    case .left: return left
                    }
                }
            }

            struct Side: Hashable {
                var width: CGFloat
                var color: BrowserColor
                var style: LineStyle

                static let initial: Side = Side(
                    width: 3,
                    color: BrowserColor(red: 0, green: 0, blue: 0),
                    style: .none
                )

                // CSS Backgrounds 3 §3.3: if the border-style is none or hidden,
                // the used width is 0, so the initial `medium` width takes no space.
                var usedWidth: CGFloat {
                    return style == .none || style == .hidden ? 0 : width
                }
            }
        }

        struct Outline: Hashable {
            var width: CGFloat
            var color: BrowserColor?
            var style: LineStyle
        }

        enum LineStyle: Hashable {
            case none
            case hidden
            case solid
            case dashed
            case dotted
            case double
            case groove
            case ridge
            case inset
            case outset
            case other(String)

            init(css: String?) {
                switch css {
                case "none": self = .none
                case "hidden": self = .hidden
                case "solid": self = .solid
                case "dashed": self = .dashed
                case "dotted": self = .dotted
                case "double": self = .double
                case "groove": self = .groove
                case "ridge": self = .ridge
                case "inset": self = .inset
                case "outset": self = .outset
                case let value?: self = .other(value)
                case nil: self = .none
                }
            }
        }
    }
}
