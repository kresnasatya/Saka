@preconcurrency import Dispatch
import Testing

@testable import Engine
@testable import Platform

@Suite struct MemoryPressureMonitorTests {
    @Test(arguments: [
        (.normal, .normal), (.warning, .warning), (.critical, .critical),
        ([.normal, .warning], .warning), ([.warning, .critical], .critical),
    ] as [(DispatchSource.MemoryPressureEvent, MemoryPressure)])
    func theWorstLevelCounts(event: DispatchSource.MemoryPressureEvent, expected: MemoryPressure) {
        #expect(MemoryPressure(event) == expected)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellingStopsWatching() async {
        let watching: Task<Void, Never> = Task { for await _ in MemoryPressureMonitor.changes() {} }
        watching.cancel()
        await watching.value
    }
}
