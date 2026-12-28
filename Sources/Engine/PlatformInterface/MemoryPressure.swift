// MARK: - MemoryPressure

package enum MemoryPressure: Sendable {
    case normal
    case warning
    case critical

    package func reachedEngine() async {
        await ResponseCache.shared.adapt(to: self)
    }
}
