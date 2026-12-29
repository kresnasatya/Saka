import Foundation

// MARK: - MeasuredWidths

struct MeasuredWidths {
    enum Kind {
        case outer
        case content
        case used
    }

    let kind: Kind
    let zoom: CGFloat
    let available: CGFloat
    let widths: IntrinsicWidths
}
