import CoreImage
import Engine
import Platform
import SwiftUI

final class ContentLayerView: NSView {
    override var isFlipped: Bool { true }
    private let contentLayer = CALayer()
    private let scrollbarLayer = CALayer()
    private var presenter: ContentPresenter?
    private weak var browser: Browser?

    private func ensureLayers() {
        guard contentLayer.superlayer == nil else { return }
        wantsLayer = true
        layer?.masksToBounds = true
        contentLayer.contentsGravity = .topLeft
        scrollbarLayer.cornerRadius = 4
        layer?.addSublayer(contentLayer)
        layer?.addSublayer(scrollbarLayer)
    }

    func attach(_ browser: Browser) {
        self.browser = browser
        ensureLayers()
        if presenter == nil {
            presenter = ContentPresenter(
                contentLayer: contentLayer,
                scrollbarLayer: scrollbarLayer,
                measure: browser.measure
            )
            presenter?.setViewSize(Size(cgSize: bounds.size))
        }
        browser.frameLane.showFrames(with: { [weak presenter] (frame: PresentedFrame) in presenter?.enqueue(frame) })
    }

    func detach() {
        browser?.frameLane.showFrames(with: nil)
        presenter = nil
    }

    func apply(_ browser: Browser) {
        self.browser = browser
        ensureLayers()
    }

    override func layout() {
        super.layout()
        presenter?.setViewSize(Size(cgSize: bounds.size))
        presentCurrentFrame()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func presentCurrentFrame() {
        guard let browser else { return }
        presenter?.enqueue(browser.presentedFrame)
    }
}

struct BrowserContentView: NSViewRepresentable {
    let browser: Browser

    func makeNSView(context: Context) -> ContentLayerView {
        let view = ContentLayerView()
        view.attach(browser)
        view.apply(browser)
        return view
    }

    func updateNSView(_ view: ContentLayerView, context: Context) {
        view.apply(browser)
    }

    static func dismantleNSView(_ view: ContentLayerView, coordinator: ()) {
        view.detach()
    }
}
