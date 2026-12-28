import Dispatch
import Engine

// MARK: - MemoryPressureMonitor

enum MemoryPressureMonitor {
    static func changes() -> AsyncStream<MemoryPressure> {
        return AsyncStream(MemoryPressure.self, { (continuation: AsyncStream<MemoryPressure>.Continuation) in
            let source: any DispatchSourceMemoryPressure = DispatchSource.makeMemoryPressureSource(
                eventMask: [.normal, .warning, .critical], queue: .global(qos: .utility)
            )
            source.setEventHandler(handler: { continuation.yield(MemoryPressure(source.data)) })
            continuation.onTermination = { _ in source.cancel() }
            source.activate()
        })
    }
}

// MARK: - MemoryPressure conversion

extension MemoryPressure {
    init(_ event: DispatchSource.MemoryPressureEvent) {
        if event.contains(.critical) {
            self = .critical
        } else {
            self = event.contains(.warning) ? .warning : .normal
        }
    }
}
