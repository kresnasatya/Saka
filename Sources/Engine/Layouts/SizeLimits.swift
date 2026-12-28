import Foundation

// MARK: - SizeLimits

struct SizeLimits: Equatable {
    var minimum: CGFloat
    var maximum: CGFloat

    static let none: SizeLimits = SizeLimits(minimum: 0, maximum: .infinity)

    // CSS 2.1 §10.4 and §10.7: the largest size counts first, and the smallest size wins over it.
    func clamp(_ size: CGFloat) -> CGFloat {
        return max(minimum, min(size, maximum))
    }

    func clamp(_ widths: IntrinsicWidths) -> IntrinsicWidths {
        return IntrinsicWidths(minContent: clamp(widths.minContent), maxContent: clamp(widths.maxContent))
    }
}

// MARK: - SizeSpace

struct SizeSpace {
    let available: CGFloat?
    let zoom: CGFloat
    let edges: CGFloat
}

// MARK: - Content sizes

extension BoxStyle.Size {
    func widthLimits(in space: SizeSpace) -> SizeLimits {
        return limits(constraints.minimum.width, constraints.maximum.width, in: space)
    }

    func heightLimits(in space: SizeSpace) -> SizeLimits {
        return limits(constraints.minimum.height, constraints.maximum.height, in: space)
    }

    // CSS 2.1 §10.4 and §10.7: a percentage of an unknown size counts as 0 or as none.
    private func limits(_ minimum: Length?, _ maximum: Length?, in space: SizeSpace) -> SizeLimits {
        guard minimum != nil || maximum != nil else { return .none }
        return SizeLimits(minimum: content(minimum, in: space) ?? 0, maximum: content(maximum, in: space) ?? .infinity)
    }

    func content(_ length: Length?, in space: SizeSpace) -> CGFloat? {
        guard let length: Length, let available: CGFloat = length.percent == 0 ? 0 : space.available else { return nil }
        return boxSizing.contentSize(
            specified: max(0, length.resolved(available: available, zoom: space.zoom)),
            paddingAndBorder: space.edges
        )
    }
}
