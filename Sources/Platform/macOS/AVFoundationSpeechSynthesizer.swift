import Engine
import AVFoundation

// MARK: - AVFoundationSpeechSynthesizer

@MainActor
final class AVFoundationSpeechSynthesizer: NSObject, SpeechSynthesizer {
    private let synthesizer: AVSpeechSynthesizer = AVSpeechSynthesizer()
    private var current: (utterance: AVSpeechUtterance, onFinish: @MainActor @Sendable () -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String, onFinish: @escaping @MainActor @Sendable () -> Void) {
        let utterance: AVSpeechUtterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        current = (utterance, onFinish)
        synthesizer.speak(utterance)
    }

    func stop() {
        current = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func ended(_ utterance: AVSpeechUtterance) {
        guard let current, current.utterance === utterance else { return }
        self.current = nil
        current.onFinish()
    }
}

// MARK: - AVSpeechSynthesizerDelegate

extension AVFoundationSpeechSynthesizer: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        nonisolated(unsafe) let utterance: AVSpeechUtterance = utterance
        Task { @MainActor in self.ended(utterance) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        nonisolated(unsafe) let utterance: AVSpeechUtterance = utterance
        Task { @MainActor in self.ended(utterance) }
    }
}
