import Foundation

// MARK: - AbsoluteAxis

struct AbsoluteAxis {
    let container: AxisSpan
    let start: CGFloat?
    let end: CGFloat?
    let staticStart: CGFloat

    // CSS 2.1 §10.3.7: what is "auto" follows from the containing block and the rest, and the end
    // gives way when nothing is. The result has the margin edge as its start and the content as its length.
    func placed(size: CGFloat?, outside: CGFloat, fitting: (CGFloat) -> CGFloat) -> AxisSpan {
        let room: CGFloat = container.length - outside
        if let start: CGFloat {
            let length: CGFloat = size ?? end.map({ max(0, room - start - $0) }) ?? fitting(max(0, room - start))
            return AxisSpan(start: container.start + start, length: length)
        }
        if let end: CGFloat {
            let length: CGFloat = size ?? fitting(max(0, room - end))
            return AxisSpan(start: container.end - end - outside - length, length: length)
        }
        return AxisSpan(start: staticStart, length: size ?? fitting(max(0, container.end - staticStart - outside)))
    }
}

// MARK: - AxisSpan

struct AxisSpan: Equatable {
    var start: CGFloat
    var length: CGFloat

    var end: CGFloat { start + length }
}
