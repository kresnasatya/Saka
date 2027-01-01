import Foundation

// MARK: - TabQuestion

enum TabQuestion: Sendable {
    case linkURL(x: CGFloat, y: CGFloat)
    case selectedText
    case scrollbarCommands
    case keyUsed(KeyInput)
}

// MARK: - TabAnswer

enum TabAnswer: Sendable {
    case used(Bool)
    case link(WebURL?)
    case text(String)
    case commands([DisplayOp])
}
