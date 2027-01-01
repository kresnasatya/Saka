// MARK: - StyleResources

struct StyleResources {
    var backgrounds: [StyleBackground] = []
    var links: [StyleLink] = []
}

// MARK: - StyleBackground

struct StyleBackground {
    let node: NodeID
    let image: String
}

// MARK: - StyleLink

struct StyleLink {
    let node: NodeID
    let href: String
}
