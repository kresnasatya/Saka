import Foundation
import Testing

@testable import Engine

@Suite struct DocumentIDTests {
    @Test func idsMadeOnManyThreadsAreAllDifferent() {
        let perThread: Int = 2000
        let threads: Int = 8
        let made: UnsafeMutableBufferPointer<UInt32> = .allocate(capacity: perThread * threads)
        made.initialize(repeating: 0)
        defer { made.deallocate() }
        nonisolated(unsafe) let slots: UnsafeMutableBufferPointer<UInt32> = made

        DispatchQueue.concurrentPerform(iterations: threads, execute: { (thread: Int) in
            for index: Int in 0..<perThread { slots[thread * perThread + index] = DocumentID.make().raw }
        })

        #expect(Set(made).count == perThread * threads)
    }
}
