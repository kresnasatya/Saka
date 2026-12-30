// MARK: - Keyboard input

extension BrowserTab {
    @discardableResult
    public func pressKey(_ input: KeyInput) -> Bool {
        return focusedFrame.pressKey(input)
    }

    public func releaseKey(_ input: KeyInput) {
        focusedFrame.releaseKey(input)
    }
}
