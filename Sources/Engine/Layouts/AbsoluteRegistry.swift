// MARK: - AbsoluteRegistry

struct AbsoluteRegistry {
    private var containers: [LayoutID: LayoutID] = [:]
    private var boxes: [LayoutID: [LayoutID]] = [:]

    var isEmpty: Bool { containers.isEmpty }
    var all: [LayoutID] { Array(containers.keys) }

    func container(of box: LayoutID) -> LayoutID? {
        return containers[box]
    }

    func boxes(in container: LayoutID) -> [LayoutID] {
        return boxes[container] ?? []
    }

    mutating func set(_ container: LayoutID?, for box: LayoutID) {
        if let old: LayoutID = containers[box] {
            boxes[old]?.removeAll(where: { $0 == box })
            if boxes[old]?.isEmpty == true { boxes[old] = nil }
        }
        containers[box] = container
        if let container { boxes[container, default: []].append(box) }
    }

    mutating func forget(_ removed: Set<LayoutID>) {
        guard !isEmpty else { return }
        for id: LayoutID in removed {
            set(nil, for: id)
            for box: LayoutID in boxes(in: id) { set(nil, for: box) }
        }
    }
}
