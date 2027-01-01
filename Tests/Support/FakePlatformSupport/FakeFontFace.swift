import Foundation

@testable import Engine

// MARK: - FakeFontProvider

struct FakeFontProvider: FontProvider {
    func face(for description: FontDescription) -> any FontFace {
        return FakeFontFace(description)
    }
}

// MARK: - FakeFontProportions

private struct FakeFontProportions {
    let width: CGFloat
    let ascent: CGFloat
    let descent: CGFloat
    let xHeight: CGFloat

    static let plain: FakeFontProportions = FakeFontProportions(width: 0.5, ascent: 0.75, descent: 0.25, xHeight: 0.5)
    static let courierNew: FakeFontProportions = FakeFontProportions(width: 1229 / 2048, ascent: 1705 / 2048, descent: 615 / 2048, xHeight: 866 / 2048)
}

// MARK: - FakeFontFace

final class FakeFontFace: FontFace {
    private let description: FontDescription
    private let proportions: FakeFontProportions

    var size: CGFloat { CGFloat(description.size) }
    var metrics: FontMetrics { FontMetrics(ascent: size * proportions.ascent, descent: size * proportions.descent, leading: 0) }
    var xHeight: CGFloat { size * proportions.xHeight }
    private var characterWidth: CGFloat { size * proportions.width }

    private static let courierNames: Set<String> = ["courier new", "monospace"]

    init(_ description: FontDescription) {
        let first: String? = FontFamilyName.list(description.family).first?.text.lowercased()
        self.description = description
        self.proportions = first.map({ Self.courierNames.contains($0) }) == true ? .courierNew : .plain
    }

    func advance(of text: String) -> CGFloat {
        return CGFloat(text.count) * characterWidth
    }

    func caretOffsets(_ text: String) -> [CGFloat] {
        return (0...text.count).map({ CGFloat($0) * characterWidth })
    }

    func inkBounds(of text: String) -> Rect {
        return Rect(left: 0, top: -metrics.ascent, right: advance(of: text), bottom: metrics.descent)
    }

    func outline(of text: String) -> BrowserPath {
        return BrowserPath()
    }

    func isEqual(to other: any FontFace) -> Bool {
        return (other as? FakeFontFace)?.description == description
    }
}
