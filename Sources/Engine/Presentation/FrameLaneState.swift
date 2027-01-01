// MARK: - FrameLaneState

struct FrameLaneState {
    var tabs: LaneTabs = LaneTabs()
    var window: LaneWindow = LaneWindow()
    var work: LaneWork = LaneWork()
    var output: LaneOutput = LaneOutput()

    var scale: ContentScale { ContentScale(display: window.display.scale, page: tabs.current.look.zoom) }

    var scrollbar: ScrollbarGeometry? {
        guard window.size.height > 0 else { return nil }
        let scroll: ScrollState = tabs.current.scroll
        return ScrollbarGeometry(
            docHeight: scroll.maxScroll * scale.page + window.size.height,
            contentHeight: window.size.height,
            contentWidth: window.size.width,
            scroll: scroll.scroll * scale.page
        )
    }

    func frame(_ number: Int) -> PresentedFrame {
        let tab: TabPresentation = tabs.current
        return PresentedFrame(
            revision: PresentedRevision(content: output.numbers.content, sequence: output.numbers.sequence),
            frameID: number,
            content: tab.render.content,
            viewport: PresentedViewport(
                contentOffset: ContentOffset(scroll: tab.scroll.scroll * scale.page),
                scale: scale,
                canvasColor: tab.look.colors.canvas,
                scrollbar: sidebar
            )
        )
    }

    var sidebar: (frame: Rect, color: BrowserColor)? {
        guard let geometry: ScrollbarGeometry = scrollbar,
            case .rrect(let rect, _, let color)? = scrollbarBarRect(geometry, forcedColors: tabs.current.look.colors.preferences.usesForcedColors)
        else { return nil }
        return (rect, color)
    }
}
