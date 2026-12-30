// MARK: - Keyboard input

extension BrowserTab {
    // The answer says whether the page or Saka used the key.
    @discardableResult
    public func pressKey(_ input: KeyInput) -> Bool {
        return focusedFrame.pressKey(input)
    }

    public func releaseKey(_ input: KeyInput) {
        focusedFrame.releaseKey(input)
    }
}
