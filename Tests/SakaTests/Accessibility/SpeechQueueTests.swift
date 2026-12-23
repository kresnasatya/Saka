import Foundation
import Testing

@testable import Engine

@Suite @MainActor struct SpeechQueueTests {
    private let voice: RecordingVoice
    private let queue: SpeechQueue

    init() {
        voice = RecordingVoice()
        queue = SpeechQueue(synthesizer: voice)
    }

    @Test func textsAreSpokenOneAtATimeInOrder() {
        queue.speak("one")
        queue.speak("two")
        #expect(voice.spoken == ["one"])

        voice.finish(0)
        #expect(voice.spoken == ["one", "two"])
    }

    @Test func politeTextWaitsForEverythingElse() {
        queue.speak("page")
        queue.speakPolite("update 1")
        queue.speakPolite("update 2")
        queue.speak("focus")

        for index in 0..<4 { voice.finish(index) }
        #expect(voice.spoken == ["page", "focus", "update 1", "update 2"])
    }

    @Test func politeTextStartsAtOnceWhenNothingIsSpoken() {
        queue.speakPolite("update")
        #expect(voice.spoken == ["update"])

        voice.finish(0)
        queue.speakPolite("later")
        #expect(voice.spoken == ["update", "later"])
    }

    @Test func urgentTextReplacesEverything() {
        queue.speak("page")
        queue.speak("focus")
        queue.speakPolite("update")
        queue.speakUrgent("alert")
        #expect(voice.stops == 1)
        #expect(voice.spoken == ["page", "alert"])

        voice.finish(1)
        #expect(voice.spoken == ["page", "alert"])
    }

    @Test func stoppingDropsWhatWasWaiting() {
        queue.speak("page")
        queue.speakPolite("update")
        queue.stop()
        voice.finish(0)
        #expect(voice.spoken == ["page"])

        queue.speak("next")
        #expect(voice.spoken == ["page", "next"])
    }

    @Test func lateFinishOfAStoppedTextDoesNotEndTheNewOne() {
        queue.speak("old")
        queue.speakUrgent("new")
        queue.speak("after")

        voice.finish(0)
        #expect(voice.spoken == ["old", "new"])
        voice.finish(1)
        #expect(voice.spoken == ["old", "new", "after"])
    }

    @Test func finishReportedTwiceAdvancesOnce() {
        queue.speak("one")
        queue.speak("two")
        queue.speak("three")

        voice.finish(0)
        voice.finish(0)
        #expect(voice.spoken == ["one", "two"])
    }
}

// MARK: - RecordingVoice

@MainActor
private final class RecordingVoice: SpeechSynthesizer {
    private(set) var spoken: [String] = []
    private(set) var stops: Int = 0
    private var finishes: [@MainActor @Sendable () -> Void] = []

    func speak(_ text: String, onFinish: @escaping @MainActor @Sendable () -> Void) {
        spoken.append(text)
        finishes.append(onFinish)
    }

    func stop() {
        stops += 1
    }

    func finish(_ index: Int) {
        finishes[index]()
    }
}
