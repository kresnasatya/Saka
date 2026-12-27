import Foundation

// MARK: - LayoutStyle

struct LayoutStyle: Hashable {
    var arrangement: Arrangement
    var position: Positioning
    var overflow: Overflow
    var zIndex: Int?

    var display: Display {
        get { return arrangement.display }
        set { arrangement.display = newValue }
    }

    var grid: GridStyle {
        get { return arrangement.grid }
        set { arrangement.grid = newValue }
    }

    // CSS 2.1 Appendix E.2: positioned boxes with "z-index: auto" or 0 come after the boxes in the flow.
    var paintLevel: PaintLevel {
        guard position.kind != .staticFlow else { return PaintLevel(zIndex: 0, isPositioned: false) }
        return PaintLevel(zIndex: zIndex ?? 0, isPositioned: true)
    }

    static let initial: LayoutStyle = LayoutStyle(
        arrangement: Arrangement(display: .inline, grid: .initial),
        position: Positioning(kind: .staticFlow, insets: .auto, wasInline: false, floating: .none),
        overflow: .visible,
        zIndex: nil
    )
}

// MARK: - PaintLevel

struct PaintLevel: Comparable {
    let zIndex: Int
    let isPositioned: Bool

    static func < (a: PaintLevel, b: PaintLevel) -> Bool {
        guard a.zIndex == b.zIndex else { return a.zIndex < b.zIndex }
        return !a.isPositioned && b.isPositioned
    }
}

// MARK: - Arrangement

extension LayoutStyle {
    struct Arrangement: Hashable {
        var display: Display
        private var sharedGrid: SharedGridStyle?

        init(display: Display, grid: GridStyle) {
            self.display = display
            self.grid = grid
        }

        var grid: GridStyle {
            get { return sharedGrid?.value ?? .initial }
            set { sharedGrid = newValue == .initial ? nil : SharedGridStyle(newValue) }
        }

        func sharesGrid(with other: Arrangement) -> Bool {
            return sharedGrid === other.sharedGrid
        }
    }
}

// MARK: - Display

extension LayoutStyle {
    enum Display: Hashable {
        case inline
        case block
        case grid
        case none
        case other(String)

        var isBlockLevel: Bool {
            return self == .block || self == .grid
        }

        // CSS Display 3 §2.7: a blockified box is block-level on the outside and keeps its inside
        // layout. A value without a box of its own stays.
        static func blockified(_ css: String?) -> String {
            switch css {
            case nil, "inline", "inline-block": return "block"
            case "inline-flex": return "flex"
            case "inline-grid": return "grid"
            case "inline-table": return "table"
            case let value?: return value
            }
        }

        // CSS Display 3 §2.2 and §2.3: a value that names only the inside layout (flex,
        // grid, flow-root, table) or list-item is block-level on the outside. Saka lays
        // the children out as normal blocks, but the box still starts on its own line.
        init(css: String?) {
            switch css {
            case "block", "flex", "flow-root", "list-item", "table": self = .block
            case "grid": self = .grid
            case "none": self = .none
            case "inline": self = .inline
            case let value?: self = .other(value)
            case nil: self = .inline
            }
        }
    }
}

// MARK: - Position

extension LayoutStyle {
    enum Position: Hashable {
        case staticFlow
        case relative
        case absolute
        case fixed
        case sticky
        case other(String)

        init(css: String?) {
            switch css {
            case "static": self = .staticFlow
            case "relative": self = .relative
            case "absolute": self = .absolute
            case "fixed": self = .fixed
            case "sticky": self = .sticky
            case let value?: self = .other(value)
            case nil: self = .staticFlow
            }
        }
    }

    struct Positioning: Hashable {
        var kind: Position
        var insets: Insets
        var wasInline: Bool
        var floating: Floating
    }
}

// MARK: - Float

extension LayoutStyle {
    /// CSS 2.1 §9.3: floats are one of the three positioning schemes, so they
    /// live beside `position` rather than beside `display`.
    struct Floating: Hashable {
        var side: FloatSide
        var clear: ClearSide

        static let none: Floating = Floating(side: .none, clear: .none)
    }

    enum FloatSide: Hashable {
        case none
        case left
        case right

        init(css: String?) {
            switch css {
            case "left": self = .left
            case "right": self = .right
            default: self = .none
            }
        }
    }

    enum ClearSide: Hashable {
        case none
        case left
        case right
        case both

        init(css: String?) {
            switch css {
            case "left": self = .left
            case "right": self = .right
            case "both": self = .both
            default: self = .none
            }
        }

        func clears(_ side: FloatSide) -> Bool {
            switch (self, side) {
            case (.both, .left), (.both, .right), (.left, .left), (.right, .right): return true
            default: return false
            }
        }
    }
}

// MARK: - Overflow

extension LayoutStyle {
    enum Overflow: Hashable {
        case visible
        case hidden
        case clip
        case scroll
        case auto
        case other(String)

        init(css: String?) {
            switch css {
            case "visible": self = .visible
            case "hidden": self = .hidden
            case "clip": self = .clip
            case "scroll": self = .scroll
            case "auto": self = .auto
            case let value?: self = .other(value)
            case nil: self = .visible
            }
        }
    }
}
