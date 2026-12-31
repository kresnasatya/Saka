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
        let specifiedWidth: CGFloat? = content(width: style.width)
        let specifiedHeight: CGFloat? = content(height: style.height).map({ heightLimits.clamp($0) })
        let widthFromHeight: CGFloat? = specifiedHeight.map({ (height: CGFloat) -> CGFloat in
            ratio.map({ CGFloat($0.width(forHeight: Double(height))) }) ?? metrics.naturalSize.map({ $0.width * zoom }) ?? height
        })
        // CSS 2.1 §10.4: a limit replaces the width before the height is found.
        let width: CGFloat = widthLimits.clamp(specifiedWidth ?? widthFromHeight ?? naturalWidth)
        if let specifiedHeight: CGFloat { return Size(width: width, height: specifiedHeight) }
        guard specifiedWidth == nil else { return Size(width: width, height: heightLimits.clamp(height(forWidth: width, ratio))) }
        return withinLimits(Size(width: naturalWidth, height: height(forWidth: naturalWidth, ratio)))
    }

    private func height(forWidth width: CGFloat, _ ratio: AspectRatio?) -> CGFloat {
        return ratio.map({ CGFloat($0.height(forWidth: Double(width))) }) ?? metrics.naturalSize.map({ $0.height * zoom }) ?? width
    }

    // CSS 2.1 §10.4: the table for "auto" in both directions. The size shrinks or grows in its shape
    // until it is within the limits, and loses its shape where they contradict each other.
    private func withinLimits(_ size: Size) -> Size {
        let across: SizeLimits = widthLimits
        let down: SizeLimits = heightLimits
        guard across != .none || down != .none else { return size }
        guard size.width > 0, size.height > 0 else { return Size(width: across.clamp(size.width), height: down.clamp(size.height)) }
        let scales: [CGFloat] = [across.clamp(size.width) / size.width, down.clamp(size.height) / size.height]
        let smallest: CGFloat = min(1, scales[0], scales[1])
        let largest: CGFloat = max(1, scales[0], scales[1])
        let scale: CGFloat = smallest < 1 && largest > 1 ? 1 : smallest * largest
        return Size(width: across.clamp(size.width * scale), height: down.clamp(size.height * scale))
    }

    // CSS 2.1 §10.3.2 and §10.6.2: the CSS width and height come first. What the element itself asks for is used where one of them is auto.
    func usedSize(insteadOf own: (width: CGFloat, height: CGFloat)) -> Size {
        let ratio: AspectRatio? = style.constraints.aspectRatio
        let specifiedWidth: CGFloat? = content(width: style.width)
        let specifiedHeight: CGFloat? = content(height: style.height).map({ heightLimits.clamp($0) })
        let fromHeight: CGFloat? = specifiedHeight.flatMap({ (height: CGFloat) in ratio.map({ CGFloat($0.width(forHeight: Double(height))) }) })
        let width: CGFloat = widthLimits.clamp(specifiedWidth ?? fromHeight ?? own.width)
        let fromWidth: CGFloat? = specifiedWidth == nil ? nil : ratio.map({ CGFloat($0.height(forWidth: Double(width))) })
        return Size(width: width, height: specifiedHeight ?? heightLimits.clamp(fromWidth ?? own.height))
    }

    // CSS 2.1 §10.3.9 and §10.4
    func usedWidth(insteadOf own: CGFloat) -> CGFloat {
        return widthLimits.clamp(content(width: style.width) ?? own)
    }

    // CSS 2.1 §10.6.2 and §10.7
    func usedHeight(insteadOf own: CGFloat) -> CGFloat {
        return heightLimits.clamp(content(height: style.height) ?? own)
    }

    private var style: BoxStyle.Size { metrics.style.box.size }

    private var naturalWidth: CGFloat {
        return metrics.naturalSize.map({ $0.width * zoom }) ?? 0
    }

    // HTML §15.4.3: the width and height attributes also give the ratio "auto w / h", which
    // the image's own ratio replaces once it has loaded.
    private var aspectRatio: AspectRatio? {
        if let ratio: AspectRatio = style.constraints.aspectRatio { return ratio }
        if let natural: Size = metrics.naturalSize {
            return AspectRatio(intrinsicWidth: Double(natural.width), intrinsicHeight: Double(natural.height))
        }
        guard let width: CGFloat = metrics.attributes["width"].flatMap({ PresentationalHints.dimension($0)?.fixed }),
            let height: CGFloat = metrics.attributes["height"].flatMap({ PresentationalHints.dimension($0)?.fixed })
        else { return nil }
        return AspectRatio(intrinsicWidth: Double(width), intrinsicHeight: Double(height))
    }

    private var across: SizeSpace { SizeSpace(available: containing.width, zoom: zoom, edges: edges.horizontal) }
    private var down: SizeSpace { SizeSpace(available: containing.height, zoom: zoom, edges: edges.vertical) }
    private var widthLimits: SizeLimits {
        if case .fixed = containing.rule { return .none }
        return style.widthLimits(in: across)
    }

    private var heightLimits: SizeLimits {
        if case .flexed = containing.itemHeight { return .none }
        return style.heightLimits(in: down)
    }

    private func content(width: Length?) -> CGFloat? {
        switch containing.rule {
        case .written: return style.content(width, in: across)
        case .natural: return nil
        case .fixed(let outer): return max(0, outer - edges.horizontal)
        }
    }

    private func content(height: Length?) -> CGFloat? {
        // CSS Flexbox 1 §9.4 and §9.7: a row stretches an automatic height, and a column decides every height.
        switch containing.itemHeight {
        case .own: return style.content(height, in: down)
        case .stretched(let outer): return style.content(height, in: down) ?? max(0, outer - edges.vertical)
        case .flexed(let outer), .cell(let outer, _): return max(0, outer - edges.vertical)
        }
    }
}
