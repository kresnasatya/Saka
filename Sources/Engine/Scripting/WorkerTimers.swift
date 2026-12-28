import Foundation

// MARK: - WorkerTimers

final class WorkerTimers {
    private let call: (String, Int) -> Void
    private var timers: [Int: Timer] = [:]

    init(call: @escaping (String, Int) -> Void) {
        self.call = call
    }

    deinit {
        for timer: Timer in timers.values { timer.invalidate() }
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("__setTimeout", {
            [self] (handle: Int, time: Double) -> Void in add(handle, after: time, repeats: false)
        })
        functions.define("__setInterval", {
            [self] (handle: Int, time: Double) -> Void in add(handle, after: time, repeats: true)
        })
        functions.define("__clearInterval", {
            [self] (handle: Int) -> Void in timers.removeValue(forKey: handle)?.invalidate()
        })
    }

    private func add(_ handle: Int, after milliseconds: Double, repeats: Bool) {
        let timer: Timer = Timer(timeInterval: milliseconds / 1000, repeats: repeats, block: { [weak self] (_: Timer) -> Void in
            guard let self else { return }
            if !repeats { timers[handle] = nil }
            call(repeats ? "runInterval" : "runTimeout", handle)
        })
        timers[handle] = timer
        RunLoop.current.add(timer, forMode: .default)
    }
}
