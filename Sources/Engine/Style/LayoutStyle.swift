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

    var items: ItemsStyle {
        get { return arrangement.items }
        set { arrangement.items = newValue }
    }

    var contentVisibility: ContentVisibility {
        get { return arrangement.contentVisibility }
        set { arrangement.contentVisibility = newValue }
    }

    var placesOwnChildren: Bool {
        return display.inner == .grid || display.inner == .flex
    }

    // CSS Grid 1 §6.1, CSS Flexbox 1 §4 and CSS 2.1 §17.2: items are blocks that do not float, and the parts of a table do not float.
    enum ChildRule {
        case flow
        case items
        case table
    }

    var childRule: ChildRule {
        if placesOwnChildren { return .items }
        return display.isTableBox ? .table : .flow
    }

    static let initial: LayoutStyle = LayoutStyle(
        arrangement: Arrangement(display: .inline, items: .initial),
        position: Positioning(kind: .staticFlow, insets: .auto, wasInline: false, floating: .none),
        overflow: .visible,
        zIndex: nil
    )
}

// MARK: - PaintLevel

struct PaintLevel: Comparable {
    let zIndex: Int
    let isRaised: Bool

    static let flow: PaintLevel = PaintLevel(zIndex: 0, isRaised: false)

    static func < (a: PaintLevel, b: PaintLevel) -> Bool {
        guard a.zIndex == b.zIndex else { return a.zIndex < b.zIndex }
        return !a.isRaised && b.isRaised
    }
}

// MARK: - Arrangement

extension LayoutStyle {
    struct Arrangement: Hashable {
        var display: Display
        var contentVisibility: ContentVisibility = .visible
        private var sharedItems: SharedItemsStyle?

        init(display: Display, items: ItemsStyle) {
            self.display = display
            self.items = items
        }

        var items: ItemsStyle {
            get { return sharedItems?.value ?? .initial }
            set { sharedItems = newValue == .initial ? nil : SharedItemsStyle(newValue) }
        }

        func sharesItems(with other: Arrangement) -> Bool {
            return sharedItems === other.sharedItems
        }
    }
}

// MARK: - Display

extension LayoutStyle {
    enum Display: Hashable {
        case inline
        case inlineBox(Inside)
        case block
        case listItem
        case grid
        case flex
        case table
        case tablePart(TablePart)
        case none
        case other(String)

        var isBlockLevel: Bool {
            switch self {
            case .block, .listItem, .grid, .flex, .table: return true
            case .tablePart(let part): return !part.isColumn
            case .inline, .inlineBox, .none, .other: return false
            }
        }

        // CSS Display 3 §2.6 and §2.7: the block-level box with the same inside.
        var inner: Display {
            guard case .inlineBox(let inside) = self else { return self }
            switch inside {
            case .flow: return .block
            case .flex: return .flex
            case .grid: return .grid
            case .table: return .table
            }
        }

        // CSS 2.1 §17.2: a table, or a part of one that holds other parts.
        var isTableBox: Bool {
            switch self {
            case .table, .tablePart(.row), .inlineBox(.table): return true
            case .tablePart(let part): return part.isGroup
            default: return false
            }
        }

        // CSS Display 3 §2.7: a blockified box is block-level on the outside and keeps its inside
        // layout. A value without a box of its own stays.
        static func blockified(_ css: String?) -> String {
            switch css {
            case "inline-flex": return "flex"
            case "inline-grid": return "grid"
            case "inline-table": return "table"
            case let value? where ["block", "flex", "grid", "flow-root", "list-item", "table", "none", "contents"].contains(value): return value
            default: return "block"
            }
        }

        // CSS Display 3 §2.2 and §2.3: a value that names only the inside layout (flex,
        // grid, flow-root) or list-item is block-level on the outside. Saka lays
        // the children out as normal blocks, but the box still starts on its own line.
        init(css: String?) {
            switch css {
            case "block", "flow-root": self = .block
            case "table": self = .table
            case "list-item": self = .listItem
            case "grid": self = .grid
            case "flex": self = .flex
            case "none": self = .none
            case "inline": self = .inline
            case let value? where Inside(rawValue: value) != nil: self = .inlineBox(Inside(rawValue: value)!)
            case let value?: self = TablePart(rawValue: value).map({ .tablePart($0) }) ?? .other(value)
            case nil: self = .inline
            }
        }
    }

    // CSS Display 3 §2.6
    enum Inside: String {
        case flow = "inline-block"
        case flex = "inline-flex"
        case grid = "inline-grid"
        case table = "inline-table"
    }

    // CSS 2.1 §17.2
    enum TablePart: String {
        case header = "table-header-group"
        case body = "table-row-group"
        case footer = "table-footer-group"
        case row = "table-row"
        case cell = "table-cell"
        case caption = "table-caption"
        case column = "table-column"
        case columnGroup = "table-column-group"

        var isGroup: Bool { self == .header || self == .body || self == .footer }
        var isColumn: Bool { self == .column || self == .columnGroup }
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

        // CSS Overflow 3 §2.3: these values make a scroll container.
        var scrolls: Bool {
            return self == .hidden || self == .scroll || self == .auto
        }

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
