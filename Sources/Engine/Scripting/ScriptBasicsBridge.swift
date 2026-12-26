import Foundation

// MARK: - ScriptBasicsBridge

struct ScriptBasicsBridge {
    private let clock: PageClock

    init(clock: PageClock = PageClock()) {
        self.clock = clock
    }

    func register(on engine: any ScriptEngine) {
        engine.define("_log", { (message: String) -> Void in print(message) })

        engine.define("_parseURL", {
            (input: String, base: String) -> [String: String] in
            URLParts.parse(input, base: base)
        })

        engine.define("_randomBytes", {
            (count: Int) -> [Int] in
            var generator: SystemRandomNumberGenerator = SystemRandomNumberGenerator()
            return (0..<min(max(count, 0), 65536)).map({ (_: Int) -> Int in
                Int(UInt8.random(in: 0...255, using: &generator))
            })
        })

        engine.define("_browserFacts", { () -> [String: String] in
            [
                "userAgent": UserAgent.value,
                "platform": UserAgent.platform,
                "languages": PreferredLanguages.tags.joined(separator: ","),
                "processors": String(ProcessInfo.processInfo.activeProcessorCount),
            ]
        })

        engine.define("_timeOrigin", { [clock] () -> Double in clock.timeOrigin })
        engine.define("_performanceNow", { [clock] () -> Double in clock.milliseconds })
    }
}
