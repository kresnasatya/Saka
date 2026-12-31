import Foundation

@testable import Engine

// MARK: - RecordingVoice

@MainActor
final class RecordingVoice: SpeechSynthesizer {
    private(set) var spoken: [String] = []
    private(set) var stops: Int = 0
    private let endsAtOnce: Bool
    private var finishes: [@MainActor @Sendable () -> Void] = []

    init(endsAtOnce: Bool = false) {
        self.endsAtOnce = endsAtOnce
    }

    func speak(_ text: String, onFinish: @escaping @MainActor @Sendable () -> Void) {
        spoken.append(text)
        finishes.append(onFinish)
        if endsAtOnce { onFinish() }
    }

    func stop() {
        stops += 1
    }

    func finish(_ index: Int) {
        finishes[index]()
    }
}
