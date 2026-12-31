struct DisplaySnapshot: Sendable {
    let ops: [DisplayOp]
    let updates: [NodeKey: EffectUpdate]?
    let revision: UInt
    let canvasBackground: BrowserColor?
}
