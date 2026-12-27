import Foundation

// MARK: - ReplacedSizing

struct ReplacedSizing {
    let metrics: EmbedMetrics
    let containing: ContainingSize
    let zoom: CGFloat
    let edges: EdgeInsets

    // CSS 2.1 §10.3.2 and §10.6.2: an auto width or height follows the other one through
    // the aspect ratio, and two auto values give the image its natural size.
    var usedSize: Size {
        let ratio: AspectRatio? = aspectRatio
        let specifiedWidth: CGFloat? = contentWidth(style.width)
        let specifiedHeight: CGFloat? = contentHeight(style.height)
        let widthFromHeight: CGFloat? = specifiedHeight.map({ (height: CGFloat) -> CGFloat in
            ratio.map({ CGFloat($0.width(forHeight: Double(height))) }) ?? height
        })
        var width: CGFloat = specifiedWidth ?? widthFromHeight ?? naturalWidth
        // CSS 2.1 §10.4: max-width replaces a larger width before the height is found.
        if let limit: CGFloat = contentWidth(style.constraints.maxWidth) { width = min(width, limit) }
        if let specifiedHeight: CGFloat { return Size(width: width, height: specifiedHeight) }
        return Size(width: width, height: ratio.map({ CGFloat($0.height(forWidth: Double(width))) }) ?? width)
    }

    // CSS 2.1 §10.3.2 and §10.6.2: the CSS width and height come first. What the element itself asks for is used where one of them is auto.
    func usedSize(insteadOf own: (width: CGFloat, height: CGFloat)) -> Size {
        let ratio: AspectRatio? = style.constraints.aspectRatio
        let specifiedWidth: CGFloat? = contentWidth(style.width)
        let specifiedHeight: CGFloat? = contentHeight(style.height)
        let fromHeight: CGFloat? = specifiedHeight.flatMap({ (height: CGFloat) in ratio.map({ CGFloat($0.width(forHeight: Double(height))) }) })
        var width: CGFloat = specifiedWidth ?? fromHeight ?? own.width
        if let limit: CGFloat = contentWidth(style.constraints.maxWidth) { width = min(width, limit) }
        let fromWidth: CGFloat? = specifiedWidth == nil ? nil : ratio.map({ CGFloat($0.height(forWidth: Double(width))) })
        return Size(width: width, height: specifiedHeight ?? fromWidth ?? own.height)
    }

    private var style: BoxStyle.Size { metrics.style.box.size }

    private var naturalWidth: CGFloat {
        return metrics.image.map({ CGFloat($0.width) * zoom }) ?? 0
    }

    // HTML §15.4.3: the width and height attributes also give the ratio "auto w / h", which
    // the image's own ratio replaces once it has loaded.
    private var aspectRatio: AspectRatio? {
        if let ratio: AspectRatio = style.constraints.aspectRatio { return ratio }
        if let image: any BrowserImage = metrics.image {
            return AspectRatio(intrinsicWidth: Double(image.width), intrinsicHeight: Double(image.height))
        }
        guard let width: CGFloat = metrics.attributes["width"].flatMap({ PresentationalHints.dimension($0)?.fixed }),
            let height: CGFloat = metrics.attributes["height"].flatMap({ PresentationalHints.dimension($0)?.fixed })
        else { return nil }
        return AspectRatio(intrinsicWidth: Double(width), intrinsicHeight: Double(height))
    }

    private func contentWidth(_ length: Length?) -> CGFloat? {
        guard let length: Length else { return nil }
        return style.boxSizing.contentSize(
            specified: max(0, length.resolved(available: containing.width, zoom: zoom)),
            paddingAndBorder: edges.horizontal
        )
    }

    private func contentHeight(_ length: Length?) -> CGFloat? {
        guard let length: Length, let available: CGFloat = length.percent == 0 ? 0 : containing.height else { return nil }
        return style.boxSizing.contentSize(
            specified: max(0, length.resolved(available: available, zoom: zoom)),
            paddingAndBorder: edges.vertical
        )
    }
}
