import Foundation

// MARK: - Mouse input

extension BrowserTab {
    private static let dragDistance: CGFloat = 4

    public func click(x: CGFloat, y: CGFloat) {
        let input: MouseInput = MouseInput(position: Point(x: x, y: y))
        press(input)
        release(input)
    }

    public func move(_ input: MouseInput) {
        hover(x: input.position.x, y: input.position.y)
        pointer.pendingMove = inPage(input)
    }

    // Pointer Events 4 §11.2.12 "handle native mouse down" and §10: a canceled pointerdown keeps the mouse events away.
    public func press(_ input: MouseInput) {
        deliverPointerMove()
        let input: MouseInput = inPage(input)
        guard let target: PointerTarget = rootFrame.pointerTarget(at: input.position) else { return }
        cross(to: target, input)
        pointer.pressed?.frame?.setActiveElement(nil)
        pointer.pressed = target
        target.liveFrame?.setActiveElement(target.node)
        pointer.sendsMouseEvents = !send("pointerdown", input, to: target)
        if pointer.sendsMouseEvents { send("mousedown", input, to: target) }
    }

    // Pointer Events 4 §11.2.13 "handle native mouse up" and §11.2.15 "send click event"
    public func release(_ input: MouseInput) {
        deliverPointerMove()
        let input: MouseInput = inPage(input)
        let pressed: PointerTarget? = pointer.pressed
        let sendsMouseEvents: Bool = pointer.sendsMouseEvents
        pointer.pressed = nil
        pressed?.frame?.setActiveElement(nil)
        pointer.sendsMouseEvents = true
        guard let target: PointerTarget = rootFrame.pointerTarget(at: input.position) else { return }
        cross(to: target, input)
        send("pointerup", input, to: target)
        if sendsMouseEvents { send("mouseup", input, to: target) }
        guard let pressed, !isSelectionDrag(from: pressed, to: target), let clicked: PointerTarget = commonTarget(pressed, target) else { return }
        clicked.frame?.click(clicked.node, input.at(target.position))
    }

    // Pointer Events 4 §11.2.17 "handle native mouse move": moves between two frames arrive as one.
    func deliverPointerMove() {
        guard let input: MouseInput = pointer.pendingMove else { return }
        pointer.pendingMove = nil
        guard let target: PointerTarget = rootFrame.pointerTarget(at: input.position) else { return leavePage() }
        cross(to: target, input)
        send("pointermove", input, to: target)
        if pointer.sendsMouseEvents { send("mousemove", input, to: target) }
    }

    func leavePage() {
        pointer.pendingMove = nil
        guard let left: PointerTarget = pointer.over else { return }
        pointer.over = nil
        left.liveFrame?.js.crossMouse(from: left.node, to: nil, PageMouseEvent(type: "", input: MouseInput(position: left.position, clickCount: 0)))
    }

    // MARK: - Sending

    @discardableResult
    private func send(_ type: String, _ input: MouseInput, to target: PointerTarget) -> Bool {
        guard let frame: Frame = target.liveFrame else { return false }
        let isPressed: Bool = pointer.pressed != nil
        let isMove: Bool = type.hasSuffix("move")
        let own: MouseInput = MouseInput(position: target.position, screen: input.screen, modifiers: input.modifiers, clickCount: type.hasPrefix("mouse") && !isMove ? input.clickCount : 0)
        let event: PageMouseEvent = PageMouseEvent(type: type, input: own, button: type == "pointermove" ? -1 : 0, buttons: isPressed ? 1 : 0)
        return frame.js.dispatchMouse(event, to: target.node)
    }

    private func cross(to target: PointerTarget, _ input: MouseInput) {
        let left: PointerTarget? = pointer.over
        pointer.over = target
        guard left?.frame !== target.frame || left?.node != target.node || left?.liveFrame == nil else { return }
        let sharesFrame: Bool = left?.liveFrame === target.frame
        let event: (Point) -> PageMouseEvent = { [pointer] (position: Point) -> PageMouseEvent in
            let own: MouseInput = MouseInput(position: position, screen: input.screen, modifiers: input.modifiers, clickCount: 0)
            return PageMouseEvent(type: "", input: own, buttons: pointer.pressed == nil ? 0 : 1)
        }
        if let left, !sharesFrame { left.liveFrame?.js.crossMouse(from: left.node, to: nil, event(left.position)) }
        target.liveFrame?.js.crossMouse(from: sharesFrame ? left?.node : nil, to: target.node, event(target.position))
    }

    // Pointer Events 4 §11.4.2: a click goes to the nearest element that holds both the press and the release.
    private func commonTarget(_ pressed: PointerTarget, _ released: PointerTarget) -> PointerTarget? {
        guard let frame: Frame = released.liveFrame, pressed.liveFrame === frame else { return nil }
        let around: Set<NodeID> = Set(sequence(first: pressed.node, next: { frame.dom.flatParent(of: $0) }))
        guard let node: NodeID = sequence(first: released.node, next: { frame.dom.flatParent(of: $0) }).first(where: { around.contains($0) }) else { return nil }
        return PointerTarget(frame: frame, node: node, position: released.position)
    }

    private func isSelectionDrag(from pressed: PointerTarget, to released: PointerTarget) -> Bool {
        let distance: CGFloat = hypot(pressed.position.x - released.position.x, pressed.position.y - released.position.y)
        return distance > Self.dragDistance && !selectedText.isEmpty
    }

    private func inPage(_ input: MouseInput) -> MouseInput {
        let zoom: CGFloat = rootFrame.pageZoom
        return input.at(Point(x: input.position.x / zoom, y: input.position.y / zoom))
    }
}
