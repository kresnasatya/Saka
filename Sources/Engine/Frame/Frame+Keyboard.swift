// MARK: - Keys

extension Frame {
    // UI Events §3.5.5 and §8.3.2: a canceled keydown or keypress stops what the key does.
    func pressKey(_ input: KeyInput) -> Bool {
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
        _ = send(.up, input)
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
        switch input.key {
        case "Enter" where input.text != nil: enterKey()
        case "Backspace": edit(.deleteBackward)
        default:
            guard let text: String = input.text else { return false }
            edit(.insert(text))
        }
        return true
    }
}
