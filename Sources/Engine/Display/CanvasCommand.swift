// MARK: - CanvasCommand
struct CanvasCommand {
    let transform: CanvasTransform
    let op: CanvasOp

    func draw(on renderer: any Renderer) {
        renderer.saveState()
        renderer.concatenate(transform.matrix)
        op.draw(on: renderer)
        renderer.restoreState()
    }
}
