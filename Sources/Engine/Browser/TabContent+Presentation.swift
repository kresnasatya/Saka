import Foundation

// MARK: - Giving the page to the lane

extension TabContent {
    func requestAnimationFrame() {
        emit?(.needsAnimationFrame)
    }

    func forgetSpoken(_ freed: [NodeID], in document: DocumentID) {
        emit?(.forgotten(freed, document: document))
    }

    func commit(_ data: FrameSnapshot) {
        guard isActive, let lane else { return }
        let isNew: Bool = lane.read({ $0.tabs.current.display.revisions.paint }) != data.display.revision
        emit?(.willPaint(isNew: isNew))
        lane.commit(data, of: laneID)
    }

    func applyScroll(_ scroll: CGFloat) {
        guard isActive else { return }
        guard showsScrollBeforeRepaint(scroll) else {
            scheduleScrollPaint()
            return
        }
        emit?(.scrolled)
        lane?.scroll(to: scroll)
        scheduleScrollPaint()
    }

    func applyScrollAndUpdateInterest(scroll: CGFloat, interestTop: CGFloat, interestBottom: CGFloat) {
        guard isActive else { return }
        guard showsScrollBeforeRepaint(scroll) else {
            scheduleScrollPaint()
            return
        }
        emit?(.scrolled)
        lane?.scroll(to: scroll, interestTop: interestTop, interestBottom: interestBottom)
    }

    private func showsScrollBeforeRepaint(_ scroll: CGFloat) -> Bool {
        guard rootFrame.scrollNeedsPaint() else {
            scrollPaint.needsPaint = false
            scrollPaint.pendingTarget = nil
            return true
        }
        scrollPaint.pendingTarget = scroll
        scrollPaint.needsPaint = true
        emit?(.needsAnimationFrame)
        return rootFrame.paintedWindowCoversViewport()
    }

    func scheduleScrollPaint() {
        guard scrollPaint.needsPaint else { return }
        perform({ [self] in _ = flushScrollPaint() })
    }

    func flushScrollPaintBeforeFrame() {
        guard lane?.read({ !$0.work.isInFlight }) ?? true, flushScrollPaint() else { return }
        scrollPaint.skipsFrame = true
    }

    private func flushScrollPaint() -> Bool {
        guard scrollPaint.needsPaint else { return false }
        scrollPaint.needsPaint = false
        let target: CGFloat = scrollPaint.pendingTarget ?? rootFrame.scroll
        scrollPaint.pendingTarget = nil
        if rootFrame.repaintForScroll() { return true }
        lane?.presentScrolled(to: target)
        return false
    }
}
