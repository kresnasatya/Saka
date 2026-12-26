// MARK: - SelectorBuckets

struct SelectorBuckets {
    private(set) var universal: [Int] = []
    private(set) var byTag: [String: [Int]] = [:]
    private(set) var byClass: [String: [Int]] = [:]
    private(set) var byID: [String: [Int]] = [:]

    init(_ keys: [SelectorKey]) {
        for (index, key): (Int, SelectorKey) in keys.enumerated() {
            switch key {
            case .tag(let tag): byTag[tag, default: []].append(index)
            case .className(let name): byClass[name, default: []].append(index)
            case .id(let id): byID[id, default: []].append(index)
            case .universal: universal.append(index)
            case .host: break
            }
        }
    }
}
