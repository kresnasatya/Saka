// MARK: - SpeechSynthesizer

@MainActor
package protocol SpeechSynthesizer: AnyObject {
    func speak(_ text: String, onFinish: @escaping @MainActor @Sendable () -> Void)
    func stop()
}
