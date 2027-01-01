import Foundation
import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct TabCommandTests {
    private func names(_ commands: [TabCommand]) -> [String] {
        return commands.map({ (command: TabCommand) -> String in
            switch command {
            case .resize(let width, _): return "resize \(Int(width))"
            case .mouseMove(let input): return "move \(Int(input.position.x))"
            case .hover(let x, _): return "hover \(Int(x))"
            case .mousePress: return "press"
            case .reload: return "reload"
            default: return "other"
            }
        })
    }

    private func move(_ x: CGFloat) -> TabCommand {
        return .mouseMove(MouseInput(position: Point(x: x, y: 0)))
    }

    @Test func commandsLeaveInTheOrderTheyCame() {
        let queue: TabCommandQueue = TabCommandQueue()
        queue.push(.reload)
        queue.push(.mousePress(MouseInput(position: Point(x: 1, y: 1))))
        queue.push(.reload)
        #expect(names(queue.drain()) == ["reload", "press", "reload"])
        #expect(queue.drain().isEmpty)
    }

    @Test func ofWaitingResizesOnlyTheNewestCounts() {
        let queue: TabCommandQueue = TabCommandQueue()
        queue.push(.resize(width: 100, height: 100))
        queue.push(.reload)
        queue.push(.resize(width: 200, height: 100))
        queue.push(.resize(width: 300, height: 100))
        #expect(names(queue.drain()) == ["reload", "resize 300"])
    }

    @Test func ofMovesWithNothingBetweenOnlyTheNewestCounts() {
        let queue: TabCommandQueue = TabCommandQueue()
        queue.push(move(1))
        queue.push(move(2))
        queue.push(.hover(x: 3, y: 0))
        queue.push(.hover(x: 4, y: 0))
        queue.push(move(5))
        queue.push(move(6))
        #expect(names(queue.drain()) == ["move 2", "hover 4", "move 6"])
    }

    @Test func aMoveBeforeAPressIsKept() {
        let queue: TabCommandQueue = TabCommandQueue()
        queue.push(move(1))
        queue.push(.mousePress(MouseInput(position: Point(x: 1, y: 1))))
        queue.push(move(2))
        queue.push(move(3))
        #expect(names(queue.drain()) == ["move 1", "press", "move 3"])
    }

    @Test func aLinkRunsWhatIsSentAtOnce() throws {
        let tab: BrowserTab = BrowserTab(tabHeight: 600, tabWidth: 800)
        tab.resize(width: 300, height: 200)
        #expect(tab.tabWidth == 300 && tab.content.tabWidth == 300)
        tab.resize(width: 400, height: 200)
        #expect(tab.content.tabWidth == 400)
    }
}
