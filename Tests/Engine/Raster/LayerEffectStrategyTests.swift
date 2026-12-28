import Testing

@testable import Engine

@Suite struct LayerEffectStrategyTests {
    @Test(arguments: [
        (BrowserBlendMode?.none, true), (.normal, true), (.multiply, true), (.difference, true), (.destinationIn, false),
    ])
    func onlyModesTheWindowCanBlendSkipTheRepaint(mode: BrowserBlendMode?, skips: Bool) {
        #expect(LayerEffectStrategy.windowCanApply([NodeID(raw: 1): Self.update(mode, blur: 0)]) == skips)
    }

    @Test func oneUpdateThatNeedsARepaintDecidesForAll() {
        let updates: [NodeID: EffectUpdate] = [
            NodeID(raw: 1): Self.update(.multiply, blur: 0),
            NodeID(raw: 2): Self.update(nil, blur: 4),
        ]
        #expect(!LayerEffectStrategy.windowCanApply(updates))
    }

    private static func update(_ mode: BrowserBlendMode?, blur: Double) -> EffectUpdate {
        return EffectUpdate(
            style: PaintEffectStyle(opacity: 0.5, blendMode: mode, translation: nil, blurRadius: blur),
            isAnimatedTransform: false
        )
    }
}
