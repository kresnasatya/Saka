// MARK: - Elements by class name

extension DOMTree {
    // DOM §4.4 "list of elements with class names": in quirks mode the case of ASCII letters does not count.
    func elements(withClasses names: String, among tops: [NodeID]) -> [NodeID] {
        guard let first: NodeID = tops.first else { return [] }
        let ignoresCase: Bool = mode(of: ownerDocument(of: first)) == .quirks
        let wanted: [[UInt8]] = names.classNames.map({ $0.utf8.map({ ignoresCase ? Self.lowercased($0) : $0 }) })
        guard !wanted.isEmpty else { return [] }
        var found: [NodeID] = []
        var pending: [NodeID] = tops.reversed()
        while let candidate: NodeID = pending.popLast() {
            guard let element: ElementData = element(candidate) else { continue }
            if let value: String = element.attributes["class"] {
                let words: [Substring] = value.classNames
                let matches: Bool = wanted.allSatisfy({ (name: [UInt8]) -> Bool in
                    words.contains(where: { $0.utf8.elementsEqual(name, by: { (ignoresCase ? Self.lowercased($0) : $0) == $1 }) })
                })
                if matches { found.append(candidate) }
            }
            pending.append(contentsOf: children(of: candidate).reversed())
        }
        return found
    }

    private func mode(of document: NodeID?) -> DocumentMode {
        guard let document: NodeID else { return mode }
        return children(of: document).lazy.compactMap({ self.doctype($0) }).first?.mode ?? .quirks
    }

    private static func lowercased(_ byte: UInt8) -> UInt8 {
        return (0x41...0x5A).contains(byte) ? byte + 0x20 : byte
    }
}
