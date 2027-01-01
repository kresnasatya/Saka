// MARK: - Keyboard input

extension TabContent {
    @discardableResult
    func pressKey(_ input: KeyInput) -> Bool {
        return focusedFrame.pressKey(input)
    }

    func releaseKey(_ input: KeyInput) {
        focusedFrame.releaseKey(input)
    }
}
