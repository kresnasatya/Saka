import Foundation

// MARK: - TabCommand

enum TabCommand: Sendable {
    case load(WebURL, payload: String?)
    case open(TypedAddress)
    case dismissDidYouMean
    case reload
    case goBack
    case goForward
    case resize(width: CGFloat, height: CGFloat)
    case scrollAt(x: CGFloat, y: CGFloat, deltaY: CGFloat)
    case scrollBy(deltaY: CGFloat)
    case scrollTo(offset: CGFloat)
    case blur
    case advanceTab(isBackward: Bool)
    case pressText(x: CGFloat, y: CGFloat, clickCount: Int)
    case dragText(x: CGFloat, y: CGFloat)
    case releaseText
    case hover(x: CGFloat, y: CGFloat)
    case clearHover
    case mouseMove(MouseInput)
    case mousePress(MouseInput)
    case mouseRelease(MouseInput)
    case click(x: CGFloat, y: CGFloat)
    case pressKey(KeyInput, token: Int)
    case releaseKey(KeyInput)
    case zoomBy(increment: Bool)
    case resetZoom
    case setZoom(CGFloat)
    case animationFrame(at: TimeInterval?)
    case startPendingLayout
    case flushScrollPaint
    case scheduleScrollPaint
    case visibilityChanged
    case displayChanged
    case systemFocusLost
    case shownCursor(CursorKind)
    case needAccessibility
    case prefersDark(Bool)
    case forcedColors(Bool)
    case close
}
