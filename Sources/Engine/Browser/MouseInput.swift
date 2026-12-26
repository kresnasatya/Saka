// MARK: - MouseInput

public struct MouseInput: Sendable {
    public var position: Point
    public let screen: Point
    public let modifiers: KeyModifiers
    public let clickCount: Int

    public init(position: Point, screen: Point? = nil, modifiers: KeyModifiers = [], clickCount: Int = 1) {
        self.position = position
        self.screen = screen ?? position
        self.modifiers = modifiers
        self.clickCount = clickCount
    }

    func at(_ position: Point) -> MouseInput {
        return MouseInput(position: position, screen: screen, modifiers: modifiers, clickCount: clickCount)
    }
}
