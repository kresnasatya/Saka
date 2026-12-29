import Foundation

// MARK: - InlineTextItem

struct InlineTextItem {
    let run: InlineTextRun
    let payload: TextPayload
    var spacing: InlineSpacing
    private var measure: Measure

    private struct Measure {
        var width: CGFloat?
        let hasSoftHypen: Bool
    }

    init(run: InlineTextRun, payload: TextPayload, spacing: InlineSpacing) {
        self.run = run
        self.payload = payload
        self.spacing = spacing
        self.measure = Measure(width: nil, hasSoftHypen: inlineTextItemHasSoftHypen(payload.word))
    }

    var word: String { payload.word }
    var display: String? { payload.display }
    var fontOverride: BrowserFont? { payload.fontOverride }
    var font: BrowserFont { payload.fontOverride ?? run.font }
    var hasSoftHypen: Bool { measure.hasSoftHypen }

    var measuredWidth: CGFloat? {
        get { return measure.width }
        set { measure.width = newValue }
    }

    func withFont(_ font: BrowserFont, measuredWidthScale: CGFloat? = nil) -> InlineTextItem {
        var item: InlineTextItem = InlineTextItem(run: run.withFont(font), payload: payload, spacing: spacing)
        if let measuredWidthScale: CGFloat, let measuredWidth: CGFloat {
            item.measuredWidth = measuredWidth * measuredWidthScale
        }
        return item
    }
}

private func inlineTextItemHasSoftHypen(_ word: String) -> Bool {
    var previous: UInt8 = 0
    for byte in word.utf8 {
        if previous == 0xC2 && byte == 0xAD { return true }
        previous = byte
    }
    return false
}
