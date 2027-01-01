import Foundation

// MARK: - Commands and facts

extension TabContent {
    var facts: TabFacts {
        return TabFacts(
            url: rootFrame.url, title: rootFrame.title, isSecure: rootFrame.isSecure, isNotSecure: rootFrame.url?.scheme == "http",
            isLoaded: rootFrame.loaded, isLoading: isLoading, didYouMean: didYouMean, canGoBack: canGoBack, canGoForward: canGoForward
        )
    }

    func publishFacts() {
        guard rootFrameID != nil, frame(rootFrameID) != nil, let emit else { return }
        let current: TabFacts = facts
        guard current != lastFacts else { return }
        lastFacts = current
        emit(.facts(current))
    }

    func publishLoading() {
        guard var current: TabFacts = lastFacts, let emit, current.isLoading != isLoading else { return }
        current.isLoading = isLoading
        lastFacts = current
        emit(.facts(current))
    }

    func answer(to question: TabQuestion) -> TabAnswer {
        switch question {
        case .linkURL(let x, let y): return .link(linkURL(at: x, y: y))
        case .selectedText: return .text(selectedText)
        case .scrollbarCommands: return .commands(scrollbarCommands())
        case .keyUsed(let input): return .used(focusedFrame.pressKey(input))
        }
    }

    func run(_ command: TabCommand) {
        switch command {
        case .load(let url, let payload): load(url, payload: payload)
        case .open(let address): open(address)
        case .dismissDidYouMean: dismissDidYouMean()
        case .reload: reload()
        case .goBack: goBack()
        case .goForward: goForward()
        case .resize(let width, let height): resize(width: width, height: height)
        case .scrollAt(let x, let y, let deltaY): scrollAt(x: x, y: y, deltaY: deltaY)
        case .scrollBy(let deltaY): scrollBy(deltaY: deltaY)
        case .scrollTo(let offset): scrollTo(offset: offset)
        case .blur: blur()
        case .advanceTab(let isBackward): advanceTab(isBackward: isBackward)
        case .pressText(let x, let y, let clickCount): pressText(x: x, y: y, clickCount: clickCount)
        case .dragText(let x, let y): dragText(x: x, y: y)
        case .releaseText: releaseText()
        case .hover(let x, let y): hover(x: x, y: y)
        case .clearHover: clearHover()
        case .mouseMove(let input): move(input)
        case .mousePress(let input): press(input)
        case .mouseRelease(let input): release(input)
        case .click(let x, let y): click(x: x, y: y)
        case .pressKey(let input, let token): emit?(.answer(token: token, .used(pressKey(input))))
        case .ask(let question, let token): emit?(.answer(token: token, answer(to: question)))
        case .releaseKey(let input): releaseKey(input)
        case .zoomBy(let increment): zoomBy(increment)
        case .resetZoom: resetZoom()
        case .setZoom(let zoom): setZoom(zoom)
        case .animationFrame(let time):
            guard !scrollPaint.skipsFrame else {
                scrollPaint.skipsFrame = false
                emit?(.needsAnimationFrame)
                break
            }
            runAnimationFrame(at: time)
        case .startPendingLayout: startPendingLayout()
        case .flushScrollPaint: flushScrollPaintBeforeFrame()
        case .scheduleScrollPaint: scheduleScrollPaint()
        case .settings(let settings): change(to: settings)
        case .shownCursor(let kind): cursor = kind
        case .needAccessibility: needsAccessibility = true
        case .prefersDark(let value): prefersDark = value
        case .forcedColors(let value): forcedColors = value
        case .close:
            settings = nil
            rootFrame.closePage()
        }
        publishFacts()
    }
}
