// MARK: - SpeechQueue

@MainActor
final class SpeechQueue {
    private let synthesizer: any SpeechSynthesizer
    private var waiting: [String] = []
    private var polite: [String] = []
    private var utterance: Utterance = Utterance()

    init(synthesizer: any SpeechSynthesizer) {
        self.synthesizer = synthesizer
    }

    func speak(_ text: String) {
        waiting.append(text)
        speakNextIfIdle()
    }

    func speakPolite(_ text: String) {
        polite.append(text)
        speakNextIfIdle()
    }

    func speakUrgent(_ text: String) {
        stop()
        speak(text)
    }

    func stop() {
        waiting.removeAll()
        polite.removeAll()
        utterance.end()
        synthesizer.stop()
    }

    private func speakNextIfIdle() {
        guard !utterance.isSpeaking else { return }
        let text: String
        if !waiting.isEmpty {
            text = waiting.removeFirst()
        } else if !polite.isEmpty {
            text = polite.removeFirst()
        } else {
            return
        }
        print("SPEAK:", text)
        let token: UInt64 = utterance.begin()
        synthesizer.speak(text, onFinish: { [weak self] in self?.finished(token) })
    }

    private func finished(_ token: UInt64) {
        guard utterance.isCurrent(token) else { return }
        utterance.end()
        speakNextIfIdle()
    }
}

// MARK: - Utterance

private struct Utterance {
    private var sequence: UInt64 = 0
    private(set) var isSpeaking: Bool = false

    mutating func begin() -> UInt64 {
        sequence &+= 1
        isSpeaking = true
        return sequence
    }

    mutating func end() {
        isSpeaking = false
    }

    func isCurrent(_ token: UInt64) -> Bool {
        return isSpeaking && token == sequence
    }
}
