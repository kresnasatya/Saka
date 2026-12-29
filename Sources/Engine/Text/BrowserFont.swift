import Foundation

// MARK: - BrowserFont
public struct BrowserFont: Sendable {
    package let face: any FontFace
    let spaceWidth: CGFloat
    private let metrics: FontMetrics
    private let cache: FontMeasureCache

    init(face: any FontFace) {
        self.face = face
        self.spaceWidth = face.advance(of: " ")
        self.metrics = face.metrics
        self.cache = FontMeasureCache()
    }

    package var ascent: CGFloat { metrics.ascent }
    var descent: CGFloat { metrics.descent }
    public var linespace: CGFloat { metrics.ascent + metrics.descent + metrics.leading }
    package var size: CGFloat { face.size }
    var xHeight: CGFloat { face.xHeight }

    public func measure(_ text: String) -> CGFloat {
        profiler.count("text.measureCalls")
        return cache.width(for: text) {
            profiler.count("text.measureMisses")
            return profiler.measure("text.measure", { face.advance(of: text) })
        }
    }

    func caretOffsets(_ text: String) -> [CGFloat] {
        return face.caretOffsets(text)
    }
}

extension BrowserFont: Equatable {
    public static func == (lhs: BrowserFont, rhs: BrowserFont) -> Bool {
        return lhs.face === rhs.face || lhs.face.isEqual(to: rhs.face)
    }
}

// MARK: - Font Cache
private let fontCacheLock: NSLock = NSLock()
nonisolated(unsafe) private var fontCache: [FontDescription: BrowserFont] = [:]
let inlineDefaultFont: BrowserFont = getFont(size: 16, weight: "normal", style: "roman")

public func getFont(size: Int, weight: String, style: String, family: String = "serif") -> BrowserFont {
    profiler.count("text.fontRequests")
    return profiler.measure("text.font", {
        let key: FontDescription = FontDescription(size: size, weight: weight, style: style, family: family)
        fontCacheLock.lock()
        if let cached: BrowserFont = fontCache[key] {
            fontCacheLock.unlock()
            return cached
        }
        fontCacheLock.unlock()

        let font: BrowserFont = BrowserFont(face: size > 0 ? PlatformServices.backend.fontProvider.face(for: key) : EmptyFontFace())
        fontCacheLock.lock()
        if let existing: BrowserFont = fontCache[key] {
            fontCacheLock.unlock()
            return existing
        }
        fontCache[key] = font
        fontCacheLock.unlock()
        return font
    })
}

func fontInputs(for id: NodeID, in inputs: LayoutInputs) -> [FieldKey] {
    let owner: NodeID = inputs.inheritedStyleOwner(id)
    return [
        .style(owner, .fontWeight),
        .style(owner, .fontStyle),
        .style(owner, .fontSize),
        .style(owner, .fontFamily),
        .style(owner, .lineHeight),
    ]
}
