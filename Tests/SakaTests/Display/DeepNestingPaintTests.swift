import Foundation
import Testing

@testable import Engine

@Suite(.serialized)
struct DeepNestingPaintTests {
    @Test func paintFinishesShallowPages() async {
        await #expect(processExitsWith: .success) {
            try await Self.buildScene(depth: 5)
            for nesting: Nesting in Nesting.allCases {
                try await Self.paint(nesting, depth: 5)
            }
        }
    }

    @Test func sceneBuildFinishesThreeHundredNestedDivs() async {
        await #expect(processExitsWith: .success) {
            try await Self.buildScene(depth: 300)
        }
    }

    @Test func paintFinishesThreeHundredNestedDivs() async {
        await #expect(processExitsWith: .success) {
            try await Self.paint(.blocks, depth: 300)
        }
    }

    @Test func paintFinishesThreeHundredNestedClips() async {
        await #expect(processExitsWith: .success) {
            try await Self.paint(.clips, depth: 300)
        }
    }

    @Test func paintFinishesThreeHundredNestedScrollBoxes() async {
        await #expect(processExitsWith: .success) {
            try await Self.paint(.scrollBoxes, depth: 300)
        }
    }

    @Test func paintFinishesThreeHundredNestedFadedBoxes() async {
        await #expect(processExitsWith: .success) {
            try await Self.paint(.faded, depth: 300)
        }
    }

    // MARK: - Helpers

    private enum Nesting: String, CaseIterable {
        case blocks = "plain"
        case clips = "clip"
        case scrollBoxes = "scroll"
        case faded = "faded"

        var scopesPerLevel: Int {
            switch self {
            case .blocks: return 0
            case .clips, .scrollBoxes: return 1
            case .faded: return 2
            }
        }
    }

    @MainActor
    private static func nestedPage(_ nesting: Nesting, depth: Int) -> LayoutTestPage {
        let opening: String = String(repeating: "<div class=\"\(nesting.rawValue)\">", count: depth)
        let closing: String = String(repeating: "</div>", count: depth)
        return LayoutTestPage(
            html: "<html><body>\(opening)innermost\(closing)<p>after</p></body></html>",
            rules: """
                html, body, div, p { display: block; }
                .clip { overflow: hidden; }
                .scroll { overflow: scroll; }
                .faded { opacity: 0.99; }
                """
        )
    }

    @MainActor
    private static func buildScene(depth: Int) throws {
        let page: LayoutTestPage = nestedPage(.blocks, depth: depth)
        let tree: LayoutTree = page.tree
        var builder: PaintSceneBuilder = PaintSceneBuilder()
        var index: Int = 0
        withStackUsed(stackToUse, { index = builder.build(root: tree.rootID, tree: tree, frame: page.frame) })

        let nodes: [PaintNode] = builder.sink.scenes[index].nodes
        #expect(nodes.count > depth)
        for (index, node) in nodes.enumerated() {
            #expect(node.links.children.allSatisfy({ nodes[$0].links.parent == index }))
        }
    }

    @MainActor
    private static func paint(_ nesting: Nesting, depth: Int) throws {
        let page: LayoutTestPage = nestedPage(nesting, depth: depth)
        page.frame.setNeedsPaint()
        withStackUsed(stackToUse, { page.frame.paint(window: .full) })

        var open: Int = 0
        var depthOfText: [String: Int] = [:]
        for op: DisplayOp in page.frame.displayList {
            switch op {
            case .beginEffect: open += 1
            case .endEffect: open -= 1
            case .text(let text, _, _, _): depthOfText[text.trimmingCharacters(in: .whitespaces)] = open
            default: break
            }
            try #require(open >= 0)
        }
        #expect(open == 0)
        #expect(depthOfText == ["innermost": depth * nesting.scopesPerLevel, "after": 0])
    }

    private static let stackToUse: UInt = 7 * 1024 * 1024

    @MainActor
    private static func withStackUsed(_ bytes: UInt, from start: UInt? = nil, _ body: () -> Void) {
        var marker: UInt8 = 0
        let here: UInt = withUnsafePointer(to: &marker, { UInt(bitPattern: $0) })
        let start: UInt = start ?? here
        guard start - here < bytes else { return body() }
        withStackUsed(bytes, from: start, body)
        marker = 1
    }
}
