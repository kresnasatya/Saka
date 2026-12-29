import Foundation

final class TextRun {
    let text: String
    let starts: [Int]
    let ends: [Int]

    init(items: [InlineItem]) {
        var text: String = ""
        var starts: [Int] = []
        var ends: [Int] = []
        starts.reserveCapacity(items.count)
        ends.reserveCapacity(items.count)
        var hasSpace: Bool = false
        for item in items {
            if case .text(let data) = item {
                if !text.isEmpty, hasSpace {
                    text += " "
                }
                if case .none = data.spacing.space { hasSpace = false } else { hasSpace = true }
                starts.append(text.utf16.count)
                text += data.display ?? data.word
            } else {
                starts.append(text.utf16.count)
                hasSpace = true
            }
            ends.append(text.utf16.count)
        }
        self.text = text
        self.starts = starts
        self.ends = ends
    }

    func string(start: Int, count: Int) -> String {
        guard count > 0 else { return "" }
        let endIndex: Int = start + count - 1
        guard start >= 0, endIndex < starts.count, endIndex < ends.count else {
            return text
        }
        let lower: Int = starts[start]
        let upper: Int = ends[endIndex]
        guard upper > lower else { return "" }
        let from: String.Index = text.utf16.index(text.startIndex, offsetBy: lower)
        let to: String.Index = text.utf16.index(from, offsetBy: upper - lower)
        return String(text[from..<to])
    }
}

struct TextFragment: Equatable {
    let block: LayoutID
    let start: Int
    let count: Int
}
