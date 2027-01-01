import Foundation
import Testing

@testable import Engine

// MARK: - SlotReusePage

@MainActor
struct SlotReusePage {
    let page: LayoutTestPage

    var tree: LayoutTree { page.tree }

    init() {
        self.page = LayoutTestPage(
            html: "<div id=list class=r></div><p>after the list</p>",
            rules: """
                html { width: 600px; } body, div, p { display: block; } .f { float: left; width: 40px; height: 20px; }
                .r { position: relative; } .a { position: absolute; top: 3px; } .i { display: inline-block; } .x { display: flex; }
                """
        )
    }

    // MARK: - Changes

    func replaceRows(_ round: Int) {
        page.apply([.markup(Self.rows(round), in: "list")])
    }

    func changeAtRandom(times: Int, seed: Int) {
        var state: UInt64 = UInt64(seed) &* 0x9E37_79B9_7F4A_7C15 | 1
        func next(_ limit: Int) -> Int {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Int(state >> 33) % limit
        }
        for step: Int in 0..<times {
            let width: Int = 240 + next(5) * 90
            switch next(6) {
            case 0: page.frame.setViewport(width: CGFloat(width), height: page.frame.frameHeight); page.frame.setNeedsViewportResize()
            case 1: page.apply(.markup(Self.rows(next(9)), in: "list"))
            case 2: change(next(8), { [.remove($0)] })
            case 3:
                let name: String = ["", "f", "a", "i", "x", "r"][next(6)]
                change(next(8), { [.className(name, of: $0)] })
            case 4:
                let size: Int = 10 + next(20)
                change(next(8), { [.style("font-size", of: $0, to: "\(size)px"), .move($0, into: "list")] })
            default: change(next(8), { [.markup("new <b>words</b> <i class=f>f</i> <input> at \(step)", in: $0)] })
            }
            page.frame.render()
            expectNoStaleIDs("seed \(seed), step \(step)")
        }
        expectIncrementalMatchesFull(page)
    }

    private func change(_ row: Int, _ edits: (String) -> [PageEdit]) {
        let rows: [NodeID] = page.frame.dom.children(of: page.node("list"))
        guard rows.indices.contains(row), let name: String = page.frame.dom.attribute("id", of: rows[row]) else { return }
        for edit: PageEdit in edits(name) { page.apply(edit) }
    }

    private static func rows(_ round: Int) -> String {
        return (0..<12).map({ (row: Int) -> String in
            let name: String = ["", "f", "r", "i", "x"][(row + round) % 5]
            return "<p id=row\(row) class=\"\(name)\">row <b>\(row)</b> some words that wrap <i class=\"a\">abs</i> <span class=\"i\">in</span> <input></p>"
        }).joined()
    }

    // MARK: - Expectations

    func expectNoStaleIDs(_ place: String) {
        let tree: LayoutTree = self.tree
        let floats: FloatRegistry = tree[document: tree.rootID].floats
        let absolutes: AbsoluteRegistry = tree[document: tree.rootID].absolutes
        let named: [LayoutID] = Array(floats.boxes.keys) + Array(floats.anchors.keys) + Array(floats.wrapped.keys) + Array(floats.positioned) + absolutes.all
            + absolutes.all.compactMap({ absolutes.container(of: $0) }) + Array(tree.textRuns.keys) + Array(tree.primaryByNode.values)
        #expect(named.allSatisfy({ tree.contains($0) }), "a registry names a removed box, \(place)")
        for (node, id): (NodeID, LayoutID) in tree.primaryByNode { #expect(tree.domID(of: id) == node, "\(place)") }
        for id: LayoutID in tree.liveIDs {
            let links: LayoutLinks = tree[node: id].links
            #expect((links.children + [links.parent, links.previous].compactMap({ $0 })).allSatisfy({ tree.contains($0) }), "links of \(tree.kind(id)), \(place)")
            #expect(links.children.allSatisfy({ tree.parentID(of: $0) == id }), "children of \(tree.kind(id)), \(place)")
            guard tree.isBlock(id) else { continue }
            #expect(tree[block: id].content.inlineObjects.values.allSatisfy({ tree.resolve($0).map({ tree.contains($0) }) ?? true }), "\(place)")
        }
        #expect(tree.dependencies.namedBoxes.allSatisfy({ tree.contains($0) }), "the dependency index names a removed box, \(place)")
    }
}
