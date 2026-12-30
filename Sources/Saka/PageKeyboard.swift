import AppKit
import Engine

// MARK: - PageKeyboard

@MainActor
struct PageKeyboard {
    let browser: Browser
    let addressFocus: AddressFocus
    let openWindow: () -> Void

    func handle(_ event: NSEvent) -> Bool {
        switch event.type {
        case .keyDown: return press(event)
        case .keyUp:
            guard !isEditingText(event) else { return false }
            for input: KeyInput in KeyInput.inputs(for: event) { browser.activeTab?.releaseKey(input) }
        case .flagsChanged:
            guard !isEditingText(event), let change: ModifierKeyChange = ModifierKeyChange(event) else { return false }
            if change.isPressed { browser.activeTab?.pressKey(change.input) } else { browser.activeTab?.releaseKey(change.input) }
        default: break
        }
        return false
    }

    private func press(_ event: NSEvent) -> Bool {
        let hasCommand: Bool = event.modifierFlags.contains(.command)
        if let action: () -> Void = reservedAction(for: event) {
            run(action)
            return true
        }
        if isEditingText(event) {
            if event.keyCode == KeyCode.tab {
                addressFocus.blur()
                _ = browser.activeTab?.advanceTab(isBackward: event.modifierFlags.contains(.shift))
                return true
            }
            guard hasCommand, event.keyCode == KeyCode.r else { return false }
            run({ browser.activeTab?.reload() })
            return true
        }
        let isUsed: Bool = KeyInput.inputs(for: event).reduce(false, { (isUsed: Bool, input: KeyInput) -> Bool in
            browser.activeTab?.pressKey(input) == true || isUsed
        })
        if isUsed { return true }
        if let action: () -> Void = unusedAction(for: event) {
            run(action)
            return true
        }
        return !hasCommand
    }

    private func isEditingText(_ event: NSEvent) -> Bool {
        return event.window?.firstResponder is NSTextView
    }

    private func run(_ action: @escaping () -> Void) {
        Task { @MainActor in action() }
    }

    // MARK: - Shortcuts

    private func reservedAction(for event: NSEvent) -> (() -> Void)? {
        let flags: NSEvent.ModifierFlags = event.modifierFlags
        if flags.contains(.command) {
            switch event.keyCode {
            case KeyCode.n: return openWindow
            case KeyCode.w: return { browser.activeTab.map({ browser.closeTab($0) }) }
            default: return nil
            }
        }
        guard flags.contains(.control) else { return nil }
        switch event.keyCode {
        case KeyCode.tab: return { browser.cycleTabs() }
        case KeyCode.a: return { browser.toggleAccessibility() }
        case KeyCode.s: return { browser.advanceAccessibility() }
        case KeyCode.d: return { browser.togglePrefersDark() }
        case KeyCode.h: return { browser.toggleForcedColors() }
        case KeyCode.q: return { NSApplication.shared.terminate(nil) }
        case KeyCode.t: return { browser.newTab(WebURL("about:blank")) }
        case KeyCode.equal: return { browser.incrementZoom(true) }
        case KeyCode.minus: return { browser.incrementZoom(false) }
        case KeyCode.zero: return { browser.resetZoom() }
        case KeyCode.l: return { addressFocus.focus() }
        default: return nil
        }
    }

    private func unusedAction(for event: NSEvent) -> (() -> Void)? {
        if event.keyCode == KeyCode.tab { return { addressFocus.focus() } }
        guard event.modifierFlags.contains(.command) else { return nil }
        switch event.keyCode {
        case KeyCode.r: return { browser.activeTab?.reload() }
        case KeyCode.c: return copySelection
        case KeyCode.leftArrow: return { browser.activeTab?.goBack() }
        default: return nil
        }
    }

    private func copySelection() {
        guard let text: String = browser.activeTab?.selectedText, !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
