import Foundation
import Testing

@testable import Engine

@MainActor
func expectIncrementalMatchesFull(
    _ page: LayoutTestPage,
    within tolerance: Double = 0,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let incremental: String = renderSignature(page.frame)

    let savedDocument: LayoutTree? = page.frame.document
    page.frame.setLayoutTree(nil)
    page.frame.setNeedsLayout()
    page.frame.render()
    let full: String = renderSignature(page.frame)

    page.frame.setLayoutTree(savedDocument)
    page.frame.markStructureChanged()
    page.frame.setNeedsPaint()

    #expect(
        incremental == full || tolerance > 0 && isClose(incremental, full, within: tolerance),
        "incremental layout diverged from a full rebuild:\n\(firstDifference(incremental, full))",
        sourceLocation: sourceLocation
    )
}

private func isClose(_ lhs: String, _ rhs: String, within tolerance: Double) -> Bool {
    let separators: Set<Character> = [" ", ",", "(", ")", "\n"]
    let left: [Substring] = lhs.split(whereSeparator: { separators.contains($0) })
    let right: [Substring] = rhs.split(whereSeparator: { separators.contains($0) })
    guard left.count == right.count else { return false }
    return zip(left, right).allSatisfy({ (a: Substring, b: Substring) -> Bool in
        if a == b { return true }
        if let first: Int = Int(a), let second: Int = Int(b) { return min(abs(first), abs(second)) > 1_000_000_000 }
        guard let first: Double = Double(a), let second: Double = Double(b) else { return false }
        return abs(first - second) <= tolerance
    })
}

@MainActor
func renderSignature(_ frame: Frame) -> String {
    frame.setNeedsPaint()
    frame.paint()

    var parts: [String] = displaySignature(frame.displayList)
        .split(separator: "|")
        .map({ "display \($0)" })
    if let document = frame.document {
        appendLayoutSignature(document, document.rootID, path: "0", into: &parts)
    }
    return parts.joined(separator: "\n")
}

@MainActor
func expectAllLayoutFieldsClean(
    _ document: LayoutTree,
    sourceLocation: SourceLocation = #_sourceLocation
) {
    for id in treeToList(document, document.rootID) {
        for field in LayoutField.allCases where document.isUsed(field, at: id) {
            #expect(
                !document.isDirty(field, at: id),
                "\(layoutKindName(document.kind(id))).\(field.rawValue) is still dirty",
                sourceLocation: sourceLocation
            )
        }
    }
}

@MainActor
private func appendLayoutSignature(
    _ tree: LayoutTree,
    _ id: LayoutID,
    path: String,
    into parts: inout [String]
) {
    if tree.isText(id) { return }
    let children: [LayoutID] = tree.childrenIDs(of: id).filter({ !tree.isText($0) })
    var line: String =
        "\(path) \(layoutKindName(tree.kind(id))) \(tree.selfRect(id)) children=\(children.count)"
    if tree.isText(id) {
        let data: TextData = tree[text: id]
        line += " text=\(tree.textString(id)) width=\(data.metrics.width)"
    }
    parts.append(line)

    for (index, child) in children.enumerated() {
        appendLayoutSignature(tree, child, path: "\(path).\(index)", into: &parts)
    }
}

private func firstDifference(_ lhs: String, _ rhs: String) -> String {
    let left: [Substring] = lhs.split(separator: "\n", omittingEmptySubsequences: false)
    let right: [Substring] = rhs.split(separator: "\n", omittingEmptySubsequences: false)
    for index in 0..<max(left.count, right.count) {
        let a: Substring = index < left.count ? left[index] : "<missing>"
        let b: Substring = index < right.count ? right[index] : "<missing>"
        if a != b {
            return "line \(index + 1)\n  incremental: \(a)\n  full:        \(b)"
        }
    }
    return "signatures are equal"
}


@MainActor
func layoutKindName(_ kind: LayoutKind) -> String {
    switch kind {
    case .document:
        return "document"
    case .block:
        return "block"
    case .line:
        return "line"
    case .text:
        return "text"
    case .embed(let data):
        switch data {
        case .image:
            return "embed.image"
        case .input:
            return "embed.input"
        case .button:
            return "embed.button"
        case .iframe:
            return "embed.iframe"
        case .canvas:
            return "embed.canvas"
        }
    }
}
