// MARK: - WrittenMarkup

// HTML §8.4.3: written text goes on where the last one stopped, also inside of a tag. Saka reads the whole text
// again each time and adds only what is new, so nodes that are there already stay the same.
@MainActor
struct WrittenMarkup {
    struct Place {
        let parent: NodeID
        let end: NodeID?
        let isPage: Bool
    }

    struct Change {
        var added: [NodeID] = []
        var changed: Set<NodeID> = []
        var fresh: [NodeID] = []
        var waiting: [NodeID] = []
    }

    private struct Reading {
        let tree: DOMTree
        let root: NodeID
        let unfinished: NodeID?
        let rest: Substring?
        var nodes: [NodeID: NodeID] = [:]
    }

    private typealias Pair = (old: NodeID?, new: NodeID, parent: NodeID)

    private var place: Place
    private var text: String = ""
    private var last: Reading?

    init(at place: Place) {
        self.place = place
    }

    mutating func append(_ more: String, to dom: DOMTree) -> Change {
        text += more
        var now: Reading = read(in: dom)
        now.nodes[now.root] = place.parent
        var change: Change = Change()
        if place.isPage { showPageFacts(of: now, in: dom, &change) }
        var pending: [Pair] = [(last?.root, now.root, place.parent)]
        while let pair: Pair = pending.popLast() {
            pending += merge(pair, &now, into: dom, &change)
        }
        dom.noteForms(of: now.nodes.map({ (old: $0.key, new: $0.value) }), from: now.tree)
        sortScripts(of: now, &change)
        last = now
        forgetFinishedText(in: dom)
        return change
    }

    // HTML §13.2.6.4.7: while only the body is open, nothing that follows can change what is there already.
    private mutating func forgetFinishedText(in dom: DOMTree) {
        guard let now: Reading = last, let rest: Substring = now.rest, !rest.contains("<"),
            let body: NodeID = place.isPage ? now.tree.children(of: now.root).last(where: { now.tree.tag(of: $0) == "body" }) : now.root,
            let parent: NodeID = now.nodes[body]
        else { return }
        let old: (place: Place, text: String) = (place, text)
        place = Place(parent: parent, end: place.isPage ? nil : place.end, isPage: false)
        text = String(rest)
        var next: Reading = read(in: dom)
        next.nodes[next.root] = parent
        let tail: [NodeID] = next.tree.children(of: next.root)
        let shown: NodeID? = now.tree.children(of: body).last
        if tail.isEmpty {
            last = next
        } else if tail.count == 1, let shown: NodeID, let node: NodeID = now.nodes[shown], let text: String = next.tree.text(tail[0])?.text, text == now.tree.text(shown)?.text {
            next.nodes[tail[0]] = node
            last = next
        } else {
            (place, text) = old
        }
    }

    private func read(in dom: DOMTree) -> Reading {
        let parser: HTMLParser = place.isPage
            ? HTMLParser(body: text) : HTMLParser(fragment: text, context: dom.tag(of: place.parent), isScripting: true)
        let tree: DOMTree = parser.parse()
        let body: NodeID? = place.isPage ? nil : tree.children(of: tree.root).first(where: { tree.tag(of: $0) == "body" })
        return Reading(tree: tree, root: body ?? tree.root, unfinished: parser.unfinishedScript, rest: parser.restsAt.map({ text[$0...] }))
    }

    private func showPageFacts(of now: Reading, in dom: DOMTree, _ change: inout Change) {
        if let list: AttributeList = now.tree.element(now.root)?.list, now.tree.attributes(of: now.root) != last.flatMap({ $0.tree.attributes(of: $0.root) }) ?? [:] {
            dom.setAttributeList(list, of: place.parent)
            change.changed.insert(place.parent)
        }
        if dom.links.documents.pageDoctype == nil, let doctype: DOMDoctypeData = now.tree.links.documents.pageDoctype.flatMap({ now.tree.doctype($0) }) {
            dom.links.documents.pageDoctype = dom.createDoctype(doctype)
        }
    }

    // MARK: - Nodes

    private func merge(_ pair: Pair, _ now: inout Reading, into dom: DOMTree, _ change: inout Change) -> [Pair] {
        var before: ArraySlice<NodeID> = (pair.old.flatMap({ last?.tree.children(of: $0) }) ?? [])[...]
        var inside: [Pair] = []
        for child: NodeID in now.tree.children(of: pair.new) {
            if let old: NodeID = before.first, isSame(old, child, in: now.tree) {
                before.removeFirst()
                guard let node: NodeID = shown(old, under: pair.parent, in: dom) else { continue }
                now.nodes[child] = node
                if growText(node, from: old, to: child, now.tree, in: dom) { change.changed.insert(pair.parent) }
                inside.append((old, child, node))
                if let contents: NodeID = now.tree.templateContents(of: child), let copy: NodeID = dom.templateContents(of: node) {
                    inside.append((last?.tree.templateContents(of: old), contents, copy))
                }
                continue
            }
            let copies: [(old: NodeID, new: NodeID)] = dom.copy(child, from: now.tree)
            guard let top: NodeID = copies.first?.new else { continue }
            for copy: (old: NodeID, new: NodeID) in copies { now.nodes[copy.old] = copy.new }
            let next: NodeID? = before.lazy.compactMap({ self.shown($0, under: pair.parent, in: dom) }).first
            insert(top, into: pair.parent, before: next, in: dom)
            change.added.append(top)
        }
        for node: NodeID in before.compactMap({ shown($0, under: pair.parent, in: dom) }) {
            dom.remove(node, from: pair.parent)
            change.changed.insert(pair.parent)
        }
        return inside
    }

    private func isSame(_ old: NodeID, _ new: NodeID, in tree: DOMTree) -> Bool {
        guard let last: Reading else { return false }
        return last.tree.tag(of: old) == tree.tag(of: new) && last.tree.isText(old) == tree.isText(new) && last.tree.isComment(old) == tree.isComment(new)
    }

    private func shown(_ old: NodeID, under parent: NodeID, in dom: DOMTree) -> NodeID? {
        return last?.nodes[old].flatMap({ dom.parent(of: $0) == parent ? $0 : nil })
    }

    private func insert(_ node: NodeID, into parent: NodeID, before next: NodeID?, in dom: DOMTree) {
        let end: NodeID? = parent == place.parent ? place.end.flatMap({ dom.parent(of: $0) == parent ? $0 : nil }) : nil
        if let reference: NodeID = next ?? end {
            dom.insert(node, before: reference, in: parent)
        } else {
            dom.append(node, to: parent)
        }
    }

    private func growText(_ node: NodeID, from old: NodeID, to new: NodeID, _ tree: DOMTree, in dom: DOMTree) -> Bool {
        if let was: String = last?.tree.text(old)?.text, let text: String = tree.text(new)?.text, was != text {
            if text.hasPrefix(was) { dom.appendText(String(text.dropFirst(was.count)), to: node) } else { dom.setText(text, of: node) }
            return true
        }
        if let was: String = last?.tree.comment(old)?.data, let data: String = tree.comment(new)?.data, was != data { dom.setCommentData(data, of: node) }
        return false
    }

    // MARK: - Scripts

    // HTML §13.2.6.4.8: a script starts at its end tag. The scripts stay in the order of the text, so the first
    // ones have started before, even when their nodes had to be made again.
    private func sortScripts(of now: Reading, _ change: inout Change) {
        let count: Int = last.map({ (last: Reading) -> Int in last.tree.scripts(in: last.root).count - (last.unfinished == nil ? 0 : 1) }) ?? 0
        for (index, script): (Int, NodeID) in now.tree.scripts(in: now.root).enumerated() {
            guard let node: NodeID = now.nodes[script] else { continue }
            if index < count || script == now.unfinished { change.waiting.append(node) } else { change.fresh.append(node) }
        }
    }
}
