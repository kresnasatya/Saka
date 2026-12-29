import Foundation

// MARK: - TableStyle

// CSS 2.1 §17
struct TableStyle: Hashable {
    var spacing: Spacing
    var collapses: Bool
    var isFixed: Bool
    var verticalAlign: VerticalAlign?

    static let initial: TableStyle = TableStyle(spacing: Spacing(across: 0, down: 0), collapses: false, isFixed: false, verticalAlign: nil)
}

// MARK: - Values

extension TableStyle {
    // CSS 2.1 §17.6.1
    struct Spacing: Hashable {
        var across: CGFloat
        var down: CGFloat
    }

    // CSS 2.1 §17.5.3
    enum VerticalAlign: String {
        case baseline
        case top
        case middle
        case bottom
    }
}

// MARK: - Diff

extension TableStyle {
    func matches(_ other: TableStyle, for property: StyleProperty) -> Bool {
        switch property {
        case .borderSpacing: return spacing == other.spacing
        case .borderCollapse: return collapses == other.collapses
        case .tableLayout: return isFixed == other.isFixed
        case .verticalAlign: return verticalAlign == other.verticalAlign
        default: return true
        }
    }
}
