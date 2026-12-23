import Combine
import Engine

// MARK: - BrowserModel

@MainActor
final class BrowserModel: ObservableObject {
    nonisolated let objectWillChange: ObservableObjectPublisher = ObservableObjectPublisher()
    let browser: Browser = Browser()

    init() {
        browser.onWillChange = { [weak self] in self?.objectWillChange.send() }
    }
}
