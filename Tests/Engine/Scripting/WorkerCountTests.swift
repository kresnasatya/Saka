import Foundation
import Testing

@testable import Engine

struct WorkerCountTests {
    @Test func threadsReservingAtTheSameTimeNeverPassTheLimit() async {
        let count: WorkerCount = WorkerCount(limit: 64)
        let granted: Int = await withTaskGroup(of: Int.self, returning: Int.self) { (group: inout TaskGroup<Int>) -> Int in
            for _ in 0..<8 {
                group.addTask { () -> Int in
                    var won: Int = 0
                    for _ in 0..<50 where count.reserve() { won += 1 }
                    return won
                }
            }
            return await group.reduce(0, +)
        }
        #expect(granted == 64)
    }

    @Test func aReleasedPlaceCanBeReservedAgain() {
        let count: WorkerCount = WorkerCount(limit: 2)
        #expect(count.reserve() && count.reserve())
        #expect(!count.reserve())
        count.release()
        #expect(count.reserve())
        #expect(!count.reserve())
    }
}
