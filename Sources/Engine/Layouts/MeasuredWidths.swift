import Foundation

// MARK: - MeasuredWidths

struct MeasuredWidths {
    enum Kind {
        case outer
        case content
    }

    let kind: Kind
    let zoom: CGFloat
    let available: CGFloat
    let widths: IntrinsicWidths
}
