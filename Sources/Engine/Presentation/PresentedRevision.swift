public struct PresentedRevision: Equatable, Sendable {
    public let content: Int
    public let sequence: Int

    public init(content: Int, sequence: Int) {
        self.content = content
        self.sequence = sequence
    }

    public func isOlder(than other: PresentedRevision) -> Bool {
        return content < other.content || sequence < other.sequence
    }
}
