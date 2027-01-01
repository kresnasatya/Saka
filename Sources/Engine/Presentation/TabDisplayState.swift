struct TabDisplayState {
    var displayList: [DisplayOp] = []
    var compositedUpdates: [NodeKey: EffectUpdate] = [:]
    var revisions: FrameRevisions = FrameRevisions(paint: 0, effects: 0)
    var layoutSize: Size = .zero
}
