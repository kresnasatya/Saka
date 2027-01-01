import Foundation

struct ElementRef {
    let ref: DOMRef
}

extension ElementRef {
    var id: NodeID { ref.id }

    var dom: DOMTree { ref.dom }

    var tag: String {
        guard let element: ElementData = dom.element(id) else {
            preconditionFailure("ElementRef points at a text node")
        }
        return element.tag
    }

    var style: StyleFields {
        _read { yield ref.style }
    }

    var marks: StyleMarks {
        _read { yield ref.marks }
    }

    var children: [DOMRef] { ref.children }

    var isFocused: Bool { ref.isFocused }

    var isFocusVisible: Bool { ref.isFocusVisible }

    var isHovered: Bool { ref.isHovered }

    var attributes: [String: String] { dom.attributes(of: id) ?? [:] }

    var isChecked: Bool { dom.isChecked(id) }

    var image: (any BrowserImage)? { pageImage?.image }

    var pageImage: PageImage? { dom.side.images.images[id] }

    var backgroundImage: (any BrowserImage)? { dom.side.images.backgrounds[id] }

    var backgroundImageSource: String? { dom.side.images.backgroundSources[id] }

    @MainActor
    var frame: Frame? { dom.links.owner.tab?.frame(dom.side.embeds.frames[id]) }

    var frameSource: String? { dom.side.embeds.frameSources[id] }

    var canvasContext: CanvasRenderingContext2D? { dom.side.embeds.canvases.contexts[id] }

    var scrollOffsetY: CGFloat { dom.side.scrollOffsets[id] ?? 0 }
}
