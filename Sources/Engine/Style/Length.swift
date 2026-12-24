import Foundation

// MARK: - Length

struct Length: Equatable {
    var px: CGFloat
    var percent: CGFloat

    init(px: CGFloat, percent: CGFloat) {
        self.px = px
        self.percent = percent
    }

    init?(css: String?) {
        guard let css else { return nil }
        let trimmed: String = css.trimmingCharacters(in: .whitespaces)
        if trimmed.hasSuffix("%"), let value = Double(trimmed.dropLast()) {
            self = .percent(CGFloat(value))
        } else if trimmed.hasSuffix("px"), let value = Double(trimmed.dropLast(2)) {
            self = .px(CGFloat(value))
        } else {
            return nil
        }
    }

    static func px(_ value: CGFloat) -> Length { Length(px: value, percent: 0) }
    static func percent(_ value: CGFloat) -> Length { Length(px: 0, percent: value) }

    var fixed: CGFloat? { percent == 0 ? px : nil }

    func resolved(available: CGFloat, zoom: CGFloat) -> CGFloat {
        return px * zoom + available * percent / 100
    }
}
