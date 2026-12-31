import Foundation

// MARK: - Images

extension DOMTree {
    func setPageImage(_ image: PageImage?, of id: NodeID) {
        side.images.images[id] = image
        side.images.revision &+= 1
    }

    func setBackgroundSource(_ source: String, of id: NodeID) {
        side.images.backgroundSources[id] = source
        side.images.backgrounds[id] = nil
    }

    func setBackgroundImage(_ image: any BrowserImage, of id: NodeID) {
        side.images.backgrounds[id] = image
    }
}

// MARK: - Frames

extension DOMTree {
    func setFrame(_ frame: FrameID, of id: NodeID) {
        side.embeds.frames[id] = frame
    }

    func setFrameSource(_ source: String?, of id: NodeID) {
        side.embeds.frameSources[id] = source
    }

    func removeFrame(of id: NodeID) {
        side.embeds.frames[id] = nil
        side.embeds.frameSources[id] = nil
    }
}

// MARK: - Canvases

extension DOMTree {
    func setCanvasContext(_ context: CanvasRenderingContext2D?, of id: NodeID) {
        side.embeds.canvases.contexts[id] = context
    }

    func takeCanvasContext(of id: NodeID) -> CanvasRenderingContext2D? {
        return side.embeds.canvases.contexts.removeValue(forKey: id)
    }
}

// MARK: - Scroll offsets

extension DOMTree {
    func setScrollOffset(_ offset: CGFloat, of id: NodeID) {
        side.scrollOffsets[id] = offset
    }
}
