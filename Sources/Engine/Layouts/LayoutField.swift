import Foundation

// MARK: - LayoutField

enum LayoutField: UInt8, CaseIterable {
    case x
    case y
    case width
    case height
    case zoom
    case children
    case previous
    case font
    case ascent
    case descent
    case inlineContent

    var mask: UInt16 { return 1 << UInt16(rawValue) }

    var name: String { return String(describing: self) }

    static let allMask: UInt16 = LayoutField.allCases.reduce(0) { mask, field in
        mask | field.mask
    }
}
