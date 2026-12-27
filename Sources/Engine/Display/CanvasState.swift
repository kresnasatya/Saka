// MARK: - CanvasState
struct CanvasState {
    var style: CanvasStyle = CanvasStyle(fillStyle: .color("black"), strokeStyle: .color("black"), font: .standard, lineWidth: 1)
    var transform: CanvasTransform = .identity
}
