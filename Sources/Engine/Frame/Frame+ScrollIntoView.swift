import Foundation

// MARK: - Scrolling an element into view

extension Frame {
    struct ScrollIntoView {
        let alignment: ScrollAlignment
        let isSmooth: Bool
        let stopsAtNearest: Bool
    }

    // CSSOM View §6.1 "scroll a target into view": from the innermost box that scrolls to the outermost, and on
    // through the pages around it as long as they have the same origin.
    func scrollIntoView(_ target: NodeID, _ request: ScrollIntoView) {
        var frame: Frame = self
        var node: NodeID = target
        guard var span: ClosedRange<CGFloat> = boundingRect(of: target).map({ $0.top...$0.bottom }) else { return }
        while true {
            if frame.scrollBoxes(around: node, &span, request) { return }
            span = span.moved(by: -frame.scrollViewport(to: span, request))
            guard !request.stopsAtNearest, let parent: Frame = frame.parentFrame, parent.origin.isSameOrigin(as: origin),
                let element: NodeID = frame.links.element, let place: Point = parent.contentOrigin(of: element)
            else { return }
            span = span.moved(by: place.y)
            frame = parent
            node = element
        }
    }

    private func scrollBoxes(around target: NodeID, _ span: inout ClosedRange<CGFloat>, _ request: ScrollIntoView) -> Bool {
        var current: DOMRef? = dom.ref(target).flatParent
        while let node: DOMRef = current {
            current = node.flatParent
            guard node.style.computed.layout.overflow == .scroll, let laidOut: LaidOutDocument, let id: LayoutID = laidOut.tree.primaryLayout(for: node.id), laidOut.tree.isBlock(id),
                let box: Rect = paddingRect(of: node.id)
            else { continue }
            let old: CGFloat = laidOut.scrollOffset(id)
            let new: CGFloat = max(0, min(old + request.alignment.distance(from: span, to: box.top...box.bottom), laidOut.tree.blockScrollRange(id)))
            if new != old {
                dom.side.scrollOffsets[node.id] = new
                setNeedsPaint()
                span = span.moved(by: old - new)
            }
            if request.stopsAtNearest { return true }
        }
        return false
    }

    private func scrollViewport(to span: ClosedRange<CGFloat>, _ request: ScrollIntoView) -> CGFloat {
        let old: CGFloat = scroll
        let new: CGFloat = max(0, min(old + request.alignment.distance(from: span, to: 0...max(frameHeight, 0)), maxScroll))
        guard new != old else { return 0 }
        if request.isSmooth {
            state.runtime.animation.tween = ScrollTween(from: old, to: new)
            requestAnimationFrame()
        } else if let tab: BrowserTab, tab.browser?.activeTab === tab {
            scrollTo(offset: new)
        } else {
            state.runtime.animation.tween = nil
            setScroll(new)
            state.layout.scroll.interestTop = max(0, new - frameHeight)
            state.display.paint.isNeeded = true
        }
        return new - old
    }
}

// MARK: - Moving a span

private extension ClosedRange<CGFloat> {
    func moved(by distance: CGFloat) -> ClosedRange<CGFloat> {
        return (lowerBound + distance)...(upperBound + distance)
    }
}
