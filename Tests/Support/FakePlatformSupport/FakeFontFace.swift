import Foundation

@testable import Engine

// MARK: - FakeFontProvider

struct FakeFontProvider: FontProvider {
    func face(for description: FontDescription) -> any FontFace {
        return FakeFontFace(description)
    }
}

// MARK: - FakeFontFace

final class FakeFontFace: FontFace {
    private let description: FontDescription

    var size: CGFloat { CGFloat(description.size) }
    var metrics: FontMetrics { FontMetrics(ascent: size * 0.75, descent: size * 0.25, leading: 0) }
    var xHeight: CGFloat { size / 2 }
    private var characterWidth: CGFloat { size / 2 }

    init(_ description: FontDescription) {
        self.description = description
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
