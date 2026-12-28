import Foundation

// MARK: - ScriptBasicsBridge

struct ScriptBasicsBridge {
    private let clock: PageClock

    init(clock: PageClock = PageClock()) {
        self.clock = clock
    }

    func register(on functions: any ScriptFunctions) {
        functions.define("_log", { [write = ScriptOutput.write] (message: String) -> Void in write(message) })

        functions.define("_parseURL", {
            (input: String, base: String) -> [String: String] in
            URLParts.parse(input, base: base)
        })

        functions.define("_randomBytes", {
            (count: Int) -> [Int] in
            var generator: SystemRandomNumberGenerator = SystemRandomNumberGenerator()
            return (0..<min(max(count, 0), 65536)).map({ (_: Int) -> Int in
                Int(UInt8.random(in: 0...255, using: &generator))
            })
        })

        functions.define("_browserFacts", { () -> [String: String] in
            [
                "userAgent": UserAgent.value,
                "platform": UserAgent.platform,
                "languages": PreferredLanguages.tags.joined(separator: ","),
                "processors": String(ProcessInfo.processInfo.activeProcessorCount),
            ]
        })

        functions.define("_timeOrigin", { [clock] () -> Double in clock.timeOrigin })
        functions.define("_performanceNow", { [clock] () -> Double in clock.milliseconds })
    }
}
