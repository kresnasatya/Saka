// MARK: - Keys

extension Frame {
    // UI Events §3.5.5 and §8.3.2: a canceled keydown or keypress stops what the key does.
    func pressKey(_ input: KeyInput) -> Bool {
        if !input.isRepeat { tab?.pressedByKey = nil }
        let page: DOMTree = dom
        if send(.down, input) { return true }
        guard takesKeys(for: page) else { return true }
        if input.text != nil {
            if send(.press, input) { return true }
            guard takesKeys(for: page) else { return true }
        }
        return performKey(input)
    }

    func releaseKey(_ input: KeyInput) {
        let isCanceled: Bool = send(.up, input)
        guard input.key == " ", let pressed: PointerTarget = tab?.pressedByKey else { return }
        tab?.pressedByKey = nil
        guard !isCanceled, pressed.liveFrame === self, focusedElement == pressed.node else { return }
        clickFromKeyboard(pressed.node)
    }

    // HTML §6.6.2: a disabled or removed element is no focusable area.
    var focusedElement: NodeID? {
        guard let focus: NodeID, dom.isConnected(focus), !dom.isDisabledField(focus) else { return nil }
        return focus
    }

    // UI Events §3.5.6.1
    private var keyTarget: NodeID {
        return focusedElement ?? dom.children(of: dom.root).first(where: { ["body", "frameset"].contains(dom.tag(of: $0)) }) ?? dom.root
    }

    private func send(_ kind: PageKeyEvent.Kind, _ input: KeyInput) -> Bool {
        guard let js else { return false }
        return js.dispatchKey(PageKeyEvent(kind: kind, input: input), to: keyTarget)
    }

    // A handler can open another page or move the focus into another frame.
    private func takesKeys(for page: DOMTree) -> Bool {
        return dom === page && tab?.focusedFrame === self
    }

    private func performKey(_ input: KeyInput) -> Bool {
        let isText: Bool = input.text != nil
        switch input.key {
        case "Enter" where isText:
            guard let focused: NodeID = focusedElement, isPressed(focused, by: .enter) else {
                enterKey()
                break
            }
            if !input.isRepeat { clickFromKeyboard(focused) }
        case " " where isText && focusedElement.map({ isPressed($0, by: .space) }) == true:
            guard !input.isRepeat, let focused: NodeID = focusedElement else { break }
            tab?.pressedByKey = PointerTarget(frame: self, node: focused, position: .zero)
        case "ArrowDown": hasScrollElement ? scrollElementDown() : scrollDown()
        case "ArrowUp": hasScrollElement ? scrollElementUp() : scrollUp()
        case "Tab": return tab?.advanceTab() ?? false
        case "Backspace": edit(.deleteBackward)
        default:
            guard let text: String = input.text else { return false }
            edit(.insert(text))
        }
        return true
    }

    private enum PressingKey {
        case enter
        case space
    }

    private func isPressed(_ node: NodeID, by key: PressingKey) -> Bool {
        switch dom.tag(of: node) {
        case "a": return key == .enter && dom.attribute("href", of: node) != nil
        case "button": return true
        case "input":
            let type: String = dom.attribute("type", of: node)?.lowercased() ?? "text"
            return ["submit", "image", "button", "reset"].contains(type) || (key == .space && ["checkbox", "radio"].contains(type))
        default: return false
        }
    }
}
