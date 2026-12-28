import Foundation

// MARK: - AbsoluteAxis

struct AbsoluteAxis {
    let container: AxisSpan
    let start: CGFloat?
    let end: CGFloat?
    let staticPlace: StaticPlace

    // CSS 2.1 §10.3.7: what is "auto" follows from the containing block and the rest, and the end
    // gives way when nothing is. The result has the margin edge as its start and the content as its length.
    // CSS 2.1 §10.4 and §10.7: a length outside its limits is replaced by the limit, and the place found again.
    func placed(_ box: AbsoluteAxisBox, fitting: (CGFloat) -> CGFloat) -> AxisSpan {
        let found: AxisSpan = span(box.size, box, fitting: fitting)
        let length: CGFloat = box.limits.clamp(found.length)
        return length == found.length ? found : span(length, box, fitting: fitting)
    }

    private func span(_ size: CGFloat?, _ box: AbsoluteAxisBox, fitting: (CGFloat) -> CGFloat) -> AxisSpan {
        let room: CGFloat = container.length - box.outside
        if let start: CGFloat {
            let length: CGFloat = size ?? end.map({ max(0, room - start - $0) }) ?? fitting(max(0, room - start))
            let margin: CGFloat = size == nil ? 0 : end.map({ box.startMargin(in: room - start - $0 - length) }) ?? 0
            return AxisSpan(start: container.start + start + margin, length: length)
        }
        if let end: CGFloat {
            let length: CGFloat = size ?? fitting(max(0, room - end))
            return AxisSpan(start: container.end - end - box.outside - length, length: length)
        }
        let isAtStart: Bool = staticPlace.share == 0
        let length: CGFloat = size ?? fitting(max(0, isAtStart ? container.end - staticPlace.span.start - box.outside : room))
        return AxisSpan(start: staticPlace.start(of: length + box.outside), length: length)
    }
}

// MARK: - AbsoluteAxisBox

struct AbsoluteAxisBox {
    let size: CGFloat?
    let limits: SizeLimits
    let outside: CGFloat
    let margins: Margins

    // CSS 2.1 §10.3.7: two auto margins do not become negative across, and the end gives way.
    // CSS 2.1 §10.6.4: down, they stay equal.
    enum Margins {
        case across(AutoMarginPair)
        case down(AutoMarginPair)
    }

    func startMargin(in space: CGFloat) -> CGFloat {
        switch margins {
        case .across(let pair): return pair.startShare(of: pair.end ? max(0, space) : space)
        case .down(let pair): return pair.startShare(of: space)
        }
    }
}

// MARK: - StaticPlace

struct StaticPlace {
    let span: AxisSpan
    let share: CGFloat

    func start(of length: CGFloat) -> CGFloat {
        return span.start + (share == 0 ? 0 : (span.length - length) * share)
    }
}

// MARK: - AxisSpan

struct AxisSpan: Equatable {
    var start: CGFloat
    var length: CGFloat

    var end: CGFloat { start + length }
}
