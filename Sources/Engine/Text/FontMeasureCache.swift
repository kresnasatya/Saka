import Foundation

// MARK: - FontMeasureCache

final class FontMeasureCache: @unchecked Sendable {
    private let lock: NSLock = NSLock()
    private var widths: [String: CGFloat] = [:]

    func width(for text: String, compute: () -> CGFloat) -> CGFloat {
        lock.lock()
        if let cached: CGFloat = widths[text] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let width: CGFloat = compute()

        lock.lock()
        widths[text] = width
        lock.unlock()
        return width
    }
}
