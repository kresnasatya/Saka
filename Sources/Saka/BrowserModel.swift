import Combine
import Engine

// MARK: - BrowserModel

@MainActor
final class BrowserModel: ObservableObject {
    nonisolated let objectWillChange: ObservableObjectPublisher = ObservableObjectPublisher()
    let browser: Browser = Browser()

    init() {
        browser.services.showAlert = { (title: String, message: String) -> Void in AppDialogs.alert(title, message) }
        browser.services.showConfirm = { (title: String, message: String) -> Bool in AppDialogs.confirmResubmit(title, message) }
        browser.onWillChange = { [weak self] in self?.objectWillChange.send() }
    }
}
