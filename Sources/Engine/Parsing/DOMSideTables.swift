import Foundation

// MARK: - DOMSideTables

struct DOMSideTables {
    var images: ImageTable
    var embeds: EmbedTable
    var canvases: CanvasTable
    var scrollOffsets: [NodeID: CGFloat]
}

extension DOMSideTables {
    init() {
        self.images = ImageTable()
        self.embeds = EmbedTable()
        self.canvases = CanvasTable()
        self.scrollOffsets = [:]
    }

    mutating func forget(_ freed: [NodeID]) {
        guard !freed.isEmpty else { return }
        for id in freed {
            images.images[id] = nil
            images.backgrounds[id] = nil
            images.backgroundSources[id] = nil
            embeds.frames[id] = nil
            embeds.frameSources[id] = nil
            canvases.contexts[id] = nil
            scrollOffsets[id] = nil
        }
        embeds.forms.forget(freed)
        if !embeds.iframes.isEmpty {
            let gone: Set<NodeID> = Set(freed)
            embeds.iframes.removeAll(where: { gone.contains($0) })
        }
    }
}

// MARK: - ImageTable

struct ImageTable {
    var images: [NodeID: PageImage]
    var backgrounds: [NodeID: any BrowserImage]
    var backgroundSources: [NodeID: String]
    var revision: UInt64
}

extension ImageTable {
    init() {
        self.images = [:]
        self.backgrounds = [:]
        self.backgroundSources = [:]
        self.revision = 0
    }
}

// MARK: - EmbedTable

struct EmbedTable {
    var frames: [NodeID: FrameID]
    var frameSources: [NodeID: String]
    var iframes: [NodeID]
    var forms: FormOwners
}

extension EmbedTable {
    init() {
        self.frames = [:]
        self.frameSources = [:]
        self.iframes = []
        self.forms = FormOwners()
    }
}

// MARK: - CanvasTable

struct CanvasTable {
    var contexts: [NodeID: CanvasRenderingContext2D]
}

extension CanvasTable {
    init() {
        self.contexts = [:]
    }
}
