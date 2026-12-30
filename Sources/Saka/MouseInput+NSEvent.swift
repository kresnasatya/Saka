import AppKit
import Engine

// MARK: - MouseInput from AppKit

extension MouseInput {
    init(_ event: NSEvent, contentHeight: CGFloat) {
        let place: NSPoint = event.locationInWindow
        let onScreen: NSPoint = event.window?.convertPoint(toScreen: place) ?? place
        let screenHeight: CGFloat = NSScreen.screens.first?.frame.height ?? 0
        let isClick: Bool = [.leftMouseDown, .leftMouseUp].contains(event.type)
        self.init(
            position: Point(x: place.x, y: contentHeight - place.y),
            screen: Point(x: onScreen.x, y: screenHeight - onScreen.y),
            modifiers: KeyModifiers(event.modifierFlags),
            clickCount: isClick ? event.clickCount : 0
        )
    }
}
