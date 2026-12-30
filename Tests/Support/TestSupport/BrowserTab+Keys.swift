@testable import Engine

// MARK: - Keys pressed in a test

extension BrowserTab {
    func type(_ text: String) {
        for character: Character in text { tap(KeyInput(typing: character)) }
    }

    func tap(_ key: String) {
        tap(KeyInput(key: key, code: key))
    }

    func tap(_ input: KeyInput) {
        pressKey(input)
        releaseKey(input)
    }
}
