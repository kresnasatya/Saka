import Engine
import Platform
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) {
        LocalStorage.shared.flush()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        BrowserTab.showAlert = { title, message in
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = message
            alert.addButton(withTitle: "OK")
            alert.runModal()
        }
        BrowserTab.showConfirm = { title, message in
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = message
            alert.addButton(withTitle: "Resubmit")
            alert.addButton(withTitle: "Cancel")
            return alert.runModal() == .alertFirstButtonReturn
        }
    }
}

private struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void
    func makeNSView(context: Context) -> some NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let w = view.window { onWindow(w) }
        }
        return view
    }
    func updateNSView(_ nsView: NSViewType, context: Context) {}
}

@main
struct Saka: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    private let bookmarks = Bookmarks()

    init() {
        NativePlatform.install()
        NativePlatform.watchMemory()
        Self.startDiskCache()
    }

    private static func startDiskCache() {
        guard let caches: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        let directory: URL = caches.appendingPathComponent("Saka")
        Task.detached(priority: .utility, operation: {
            NativePlatform.removeSystemCache(in: directory)
            await ResponseCache.shared.persist(in: directory)
            await ResponseCache.shared.followAvailableSpace()
        })
    }

    var body: some Scene {
        WindowGroup("Saka", id: "browser", for: UUID.self) { _ in
            BrowserView(bookmarks: bookmarks)
        }
        .commands {
            CommandGroup(after: .appSettings) {
                Button("Empty Cache", action: Self.emptyCache)
            }
        }
    }

    private static func emptyCache() {
        Task { @MainActor in
            guard await !ResponseCache.shared.empty() else { return }
            BrowserTab.showAlert("The cache could not be emptied", "Some files are still in the folder Library/Caches/Saka/Responses. Saka does not use them until the next start.")
        }
    }
}

public struct BrowserView: View {
    @StateObject private var model: BrowserModel = BrowserModel()
    @State private var addressFocus: AddressFocus = AddressFocus()
    @Environment(\.openWindow) private var openWindow
    @State private var browserWindow: NSWindow?
    let bookmarks: Bookmarks

    private var app: Browser { model.browser }

    init(bookmarks: Bookmarks) {
        self.bookmarks = bookmarks
    }

    private func noteFocus(from notification: Notification) {
        guard let window: NSWindow = notification.object as? NSWindow, window === browserWindow else { return }
        noteFocus(of: window)
    }

    private func noteFocus(of window: NSWindow) {
        app.hasSystemFocus = window.isKeyWindow && !addressFocus.isEditing
    }

    public var body: some View {
        ChromeView(model: model, bookmarks: bookmarks, addressFocus: addressFocus) {
            BrowserContentView(browser: app)
                .background(app.commitedForcedColors ? Color(engine: BrowserColor(cssName: ForcedColor.canvas)) : (app.commitedPrefersDark ? Color.black : Color.white))
                .contentShape(Rectangle())
                .modifier(PageCursor(kind: app.cursor))
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { newSize in
                    app.resize(to: Size(cgSize: newSize), deferLayout: true)
                }
        }
        .background(
            WindowReader { window in
                browserWindow = window
                window.styleMask.insert(.resizable)
                window.contentMinSize = NSSize(width: 320, height: 240)
                noteFocus(of: window)
            }
        )
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { (notification: Notification) in
            guard let window: NSWindow = notification.object as? NSWindow, window === browserWindow else { return }
            app.isWindowVisible = window.occlusionState.contains(.visible)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { noteFocus(from: $0) }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { noteFocus(from: $0) }
        .onAppear {
            NSEvent.addLocalMonitorForEvents(
                matching: .keyDown,
                handler: { [weak app, addressFocus] event in
                    guard event.window === browserWindow else { return event }
                    guard let app else { return event }
                    let flags: NSEvent.ModifierFlags = event.modifierFlags
                    let isBrowserShortcut: Bool =
                        flags.contains(.control)
                        || (flags.contains(.command) && [KeyCode.n, KeyCode.w, KeyCode.r].contains(event.keyCode))
                        || event.keyCode == KeyCode.tab
                    let isEditingText: Bool = event.window?.firstResponder is NSTextView
                    if isEditingText && !isBrowserShortcut {
                        return event
                    }
                    Task { @MainActor in
                        if flags.contains(.command) && event.keyCode == KeyCode.n {
                            openWindow(id: "browser", value: UUID())
                        } else if flags.contains(.command) && event.keyCode == KeyCode.w {
                            if let tab: BrowserTab = app.activeTab {
                                app.closeTab(tab)
                            }
                        } else if flags.contains(.command) && event.keyCode == KeyCode.r {
                            app.activeTab?.reload()
                        } else if flags.contains(.command) && event.keyCode == KeyCode.c {
                            if let text: String = app.activeTab?.selectedText, !text.isEmpty {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(text, forType: .string)
                            }
                        } else if flags.contains(.command) && event.keyCode == KeyCode.leftArrow {
                            app.activeTab?.goBack()
                        } else if event.keyCode == KeyCode.downArrow {
                            if let tab = app.activeTab, tab.hasScrollElement {
                                tab.scrollElementDown()
                            } else {
                                app.activeTab?.scrollDown()
                            }
                        } else if event.keyCode == KeyCode.upArrow {
                            if let tab = app.activeTab, tab.hasScrollElement {
                                tab.scrollElementUp()
                            } else {
                                app.activeTab?.scrollUp()
                            }
                        } else if event.keyCode == KeyCode.returnKey {
                            app.activeTab?.pressKey(KeyInput(key: "Enter", code: "Enter"))
                        } else if event.keyCode == KeyCode.delete {
                            app.activeTab?.pressKey(KeyInput(key: "Backspace", code: "Backspace"))
                        } else if event.keyCode == KeyCode.tab {
                            if flags.contains(.control) {
                                app.cycleTabs()
                            } else if isEditingText {
                                addressFocus.blur()
                                _ = app.activeTab?.advanceTab()
                            } else if !(app.activeTab?.advanceTab() ?? false) {
                                addressFocus.focus()
                            }
                        } else if flags.contains(.control) {
                            switch event.keyCode {
                            case KeyCode.a:
                                app.toggleAccessibility()
                            case KeyCode.s:
                                app.advanceAccessibility()
                            case KeyCode.d:
                                app.togglePrefersDark()
                            case KeyCode.h:
                                app.toggleForcedColors()
                            case KeyCode.q:
                                NSApplication.shared.terminate(nil)
                            case KeyCode.t:
                                app.newTab(WebURL("about:blank"))
                            case KeyCode.equal:
                                app.incrementZoom(true)
                            case KeyCode.minus:
                                app.incrementZoom(false)
                            case KeyCode.zero:
                                app.resetZoom()
                            case KeyCode.l:
                                addressFocus.focus()
                            default:
                                break
                            }
                        } else if let char = event.characters, !char.isEmpty {
                            let functionKeys: ClosedRange<UInt32> = 0xF700...0xF8FF
                            let isText: Bool = char.unicodeScalars.allSatisfy({ (scalar: Unicode.Scalar) -> Bool in
                                scalar.properties.generalCategory != .control && !functionKeys.contains(scalar.value)
                            })
                            if isText { for character: Character in char { app.activeTab?.pressKey(KeyInput(typing: character)) } }
                        }
                    }
                    return nil
                }
            )
            NSEvent.addLocalMonitorForEvents(
                matching: .scrollWheel,
                handler: { [weak app] event in
                    guard event.window === browserWindow else { return event }
                    guard let app else { return event }
                    Task { @MainActor in
                        guard event.scrollingDeltaY != 0 else { return }
                        let deltaY = event.hasPreciseScrollingDeltas
                            ? event.scrollingDeltaY
                            : event.scrollingDeltaY * 18
                        let loc = event.locationInWindow
                        let y: CGFloat = app.windowSize.height - loc.y
                        if y > 0 {
                            app.activeTab?.scrollAt(x: loc.x, y: y, deltaY: deltaY)
                        } else {
                            app.activeTab?.scrollBy(deltaY: deltaY)
                        }
                    }
                    return nil
                }
            )
            NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp],
                handler: { [weak app, addressFocus] event in
                    guard let window: NSWindow = event.window, window === browserWindow, let app else { return event }
                    let type: NSEvent.EventType = event.type
                    let location: NSPoint = event.locationInWindow
                    let clickCount: Int = event.clickCount
                    let input: MouseInput = MouseInput(event, contentHeight: app.windowSize.height)
                    let consumed: Bool = MainActor.assumeIsolated {
                        let y: CGFloat = app.windowSize.height - location.y
                        switch type {
                        case .leftMouseDown:
                            guard y >= 0, window.contentReceivesPress(at: location) else { return false }
                            if app.pressScrollbar(x: location.x, y: y) { return true }
                            addressFocus.blur()
                            app.activeTab?.pressText(x: location.x, y: y, clickCount: clickCount)
                            app.activeTab?.press(input)
                            return false
                        case .leftMouseDragged:
                            guard app.isPressingScrollbar else {
                                app.activeTab?.dragText(x: location.x, y: y)
                                app.activeTab?.move(input)
                                return false
                            }
                            app.dragScrollbar(y: y)
                            return true
                        default:
                            app.activeTab?.releaseText()
                            guard app.isPressingScrollbar else {
                                Task { @MainActor in app.activeTab?.release(input) }
                                return false
                            }
                            app.releaseScrollbar()
                            return true
                        }
                    }
                    return consumed ? nil : event
                }
            )
            NSEvent.addLocalMonitorForEvents(
                matching: .otherMouseDown,
                handler: { [weak app] event in
                    guard event.window === browserWindow else { return event }
                    guard let app, event.buttonNumber == 2 else { return event }
                    Task { @MainActor in
                        let loc = event.locationInWindow
                        let y: CGFloat = app.windowSize.height - loc.y
                        guard y >= 0 else { return }
                        if let linkURL = app.activeTab?.linkURL(at: loc.x, y: y) {
                            app.newTab(linkURL)
                        }
                    }
                    return nil
                }
            )
            NSEvent.addLocalMonitorForEvents(
                matching: .mouseMoved,
                handler: { [weak app] event in
                    guard event.window === browserWindow else { return event }
                    guard let app else { return event }
                    Task { @MainActor in
                        let loc = event.locationInWindow
                        let y: CGFloat = app.windowSize.height - loc.y
                        guard y >= 0 else {
                            app.activeTab?.clearHover()
                            return
                        }
                        app.handleHover(MouseInput(event, contentHeight: app.windowSize.height))
                    }
                    return event
                })
        }
        .onChange(
            of: (app.activeTab?.title ?? "Saka"),
            perform: { newTitle in
                NSApp.keyWindow?.title = newTitle
            }
        )
        .onChange(
            of: app.tabs.isEmpty,
            perform: { (isEmpty: Bool) in
                if isEmpty { browserWindow?.close() }
            }
        )
        .task {
            app.usesAsyncLayout = true
            if let screen: NSScreen = NSScreen.main {
                app.display = DisplayInfo(screen)
            }
            BrowserTab.pageSource = { scheme, path in
                guard scheme == "about", path == "bookmarks" else { return nil }
                let items = await MainActor.run {
                    bookmarks.urls.map { url in
                    " <li><a href=\"\(url)\">\(url)</a></li>"
                    }.joined(separator: "\n")
                }
                return(
                    200, [:],
                    """
                    <html><body>
                    <h1>Bookmarks</h1>
                    <ul>\n\(items)\n</ul>
                    </body></html>
                    """
                )
            }
            if let support: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                await HSTSStore.shared.persist(to: support.appendingPathComponent("Saka/hsts.json"))
                LocalStorage.shared.persist(to: support.appendingPathComponent("Saka/LocalStorage"))
            }
            app.newTab(WebURL("https://browser.engineering"))
        }
    }
}
