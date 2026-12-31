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

    @Test func aNodeThatIsNotPaintedDoesNotForceARepaint() {
        let updates: [NodeID: EffectUpdate] = [NodeID(raw: 1): Self.update(nil, blur: 0), NodeID(raw: 9): Self.update(nil, blur: 0)]
        #expect(Self.reaches(updates, in: [Self.layer(inside: [1])]))
        #expect(Self.reaches([NodeID(raw: 9): Self.update(nil, blur: 0)], in: [Self.layer(inside: [])]))
    }

    @Test func anEffectInsideAnotherOneNeedsARepaint() {
        let updates: [NodeID: EffectUpdate] = [NodeID(raw: 2): Self.update(nil, blur: 0)]
        #expect(Self.reaches(updates, in: [Self.layer(inside: [2])]))
        #expect(!Self.reaches(updates, in: [Self.layer(inside: [1, 2])]))
    }

    private static func reaches(_ updates: [NodeID: EffectUpdate], in layers: [RasterLayer]) -> Bool {
        return LayerEffectStrategy.reachesEveryNode(of: updates, in: layers, layers.map({ LayerEffectStrategy.resolve($0, updates: updates) }))
    }

    private static func layer(inside nodes: [UInt32]) -> RasterLayer {
        let rect: Rect = Rect(left: 0, top: 0, right: 10, bottom: 10)
        var layer: RasterLayer = RasterLayer(displayItem: .rect(rect: rect, color: BrowserColor(cssName: "red")))
        layer.identity.ancestorChain = nodes.enumerated().map({ (ordinal: Int, node: UInt32) -> EffectScope in
            EffectScope(
                id: EffectScopeID(paint: 0, ordinal: ordinal),
                kind: .blend(opacity: 0.5, mode: nil),
                placement: EffectPlacement(rect: rect, node: NodeID(raw: node), animatedTransform: false)
            )
        })
        return layer
    }

    private static func update(_ mode: BrowserBlendMode?, blur: Double) -> EffectUpdate {
        return EffectUpdate(
            style: PaintEffectStyle(opacity: 0.5, blendMode: mode, translation: nil, blurRadius: blur),
            isAnimatedTransform: false
        )
    }
}
