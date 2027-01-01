import AppKit

// MARK: - AppDialogs

enum AppDialogs {
    static func alert(_ title: String, _ message: String) {
        MainActor.assumeIsolated({
            let alert: NSAlert = NSAlert()
            alert.messageText = title
            alert.informativeText = message
            alert.addButton(withTitle: "OK")
            alert.runModal()
        })
    }

    static func confirmResubmit(_ title: String, _ message: String) -> Bool {
        return MainActor.assumeIsolated({
            let alert: NSAlert = NSAlert()
            alert.messageText = title
            alert.informativeText = message
            alert.addButton(withTitle: "Resubmit")
            alert.addButton(withTitle: "Cancel")
            return alert.runModal() == .alertFirstButtonReturn
        })
    }
}
