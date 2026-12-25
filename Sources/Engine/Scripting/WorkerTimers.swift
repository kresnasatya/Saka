import Foundation

// MARK: - WorkerTimers

final class WorkerTimers {
    private let run: (String) -> Void
    private var timers: [Int: Timer] = [:]

    init(run: @escaping (String) -> Void) {
        self.run = run
    }

    deinit {
        for timer: Timer in timers.values { timer.invalidate() }
    }

    func register(on engine: any ScriptEngine) {
        engine.define("__setTimeout", {
            [self] (handle: Int, time: Double) -> Void in add(handle, after: time, repeats: false)
        })
        engine.define("__setInterval", {
            [self] (handle: Int, time: Double) -> Void in add(handle, after: time, repeats: true)
        })
        engine.define("__clearInterval", {
            [self] (handle: Int) -> Void in timers.removeValue(forKey: handle)?.invalidate()
        })
    }

    private func add(_ handle: Int, after milliseconds: Double, repeats: Bool) {
        let timer: Timer = Timer(timeInterval: milliseconds / 1000, repeats: repeats, block: { [weak self] (_: Timer) -> Void in
            guard let self else { return }
            if !repeats { timers[handle] = nil }
            run(repeats ? "__runSetInterval(\(handle))" : "__runSetTimeout(\(handle))")
        })
        timers[handle] = timer
        RunLoop.current.add(timer, forMode: .default)
    }
}
