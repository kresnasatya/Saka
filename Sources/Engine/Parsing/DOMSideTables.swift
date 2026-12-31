import Foundation

// MARK: - DOMSideTables

struct DOMSideTables {
    var images: ImageTable
    var embeds: EmbedTable
    var scrollOffsets: [NodeID: CGFloat]
    var index: NodeIndex
}

extension DOMSideTables {
    init() {
        self.images = ImageTable()
        self.embeds = EmbedTable()
        self.scrollOffsets = [:]
        self.index = NodeIndex()
    }

    mutating func forget(_ freed: [NodeID]) {
        guard !freed.isEmpty else { return }
        for id in freed {
            images.images[id] = nil
            images.backgrounds[id] = nil
            images.backgroundSources[id] = nil
            embeds.frames[id] = nil
            embeds.frameSources[id] = nil
            embeds.canvases.contexts[id] = nil
            scrollOffsets[id] = nil
        }
        embeds.forms.forget(freed)
        index.forget(freed)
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
    var canvases: CanvasTable
    var forms: FormTable
}

extension EmbedTable {
    init() {
        self.frames = [:]
        self.frameSources = [:]
        self.canvases = CanvasTable()
        self.forms = FormTable()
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
