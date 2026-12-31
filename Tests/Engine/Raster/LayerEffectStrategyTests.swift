import Testing

@testable import Engine

@Suite struct LayerEffectStrategyTests {
    @Test(arguments: [
        (BrowserBlendMode?.none, true), (.normal, true), (.multiply, true), (.difference, true), (.destinationIn, false),
    ])
    func onlyModesTheWindowCanBlendSkipTheRepaint(mode: BrowserBlendMode?, skips: Bool) {
        #expect(LayerEffectStrategy.windowCanApply([Self.key(1): Self.update(mode, blur: 0)]) == skips)
    }

    @Test func oneUpdateThatNeedsARepaintDecidesForAll() {
        let updates: [NodeKey: EffectUpdate] = [
            Self.key(1): Self.update(.multiply, blur: 0),
            Self.key(2): Self.update(nil, blur: 4),
        ]
        #expect(!LayerEffectStrategy.windowCanApply(updates))
    }

    @Test func aNodeThatIsNotPaintedDoesNotForceARepaint() {
        let updates: [NodeKey: EffectUpdate] = [Self.key(1): Self.update(nil, blur: 0), Self.key(9): Self.update(nil, blur: 0)]
        #expect(Self.reaches(updates, in: [Self.layer(inside: [1])]))
        #expect(Self.reaches([Self.key(9): Self.update(nil, blur: 0)], in: [Self.layer(inside: [])]))
    }

    @Test func anEffectInsideAnotherOneNeedsARepaint() {
        let updates: [NodeKey: EffectUpdate] = [Self.key(2): Self.update(nil, blur: 0)]
        #expect(Self.reaches(updates, in: [Self.layer(inside: [2])]))
        #expect(!Self.reaches(updates, in: [Self.layer(inside: [1, 2])]))
    }

    @Test func anUpdateIsForOneDocumentOnly() {
        let other: [NodeKey: EffectUpdate] = [Self.key(2, in: 7): Self.update(nil, blur: 0, opacity: 0.1)]
        #expect(LayerEffectStrategy.resolve(Self.layer(inside: [2]), updates: other).effect?.opacity == 0.5)
        #expect(LayerEffectStrategy.resolve(Self.layer(inside: [2]), updates: [Self.key(2): Self.update(nil, blur: 0, opacity: 0.1)]).effect?.opacity == 0.1)
    }

    private static func key(_ node: UInt32, in document: UInt32 = 1) -> NodeKey {
        return NodeKey(document: DocumentID(raw: document), node: NodeID(raw: node))
    }

    private static func reaches(_ updates: [NodeKey: EffectUpdate], in layers: [RasterLayer]) -> Bool {
        return LayerEffectStrategy.reachesEveryNode(of: updates, in: layers, layers.map({ LayerEffectStrategy.resolve($0, updates: updates) }))
    }

    private static func layer(inside nodes: [UInt32]) -> RasterLayer {
        let rect: Rect = Rect(left: 0, top: 0, right: 10, bottom: 10)
        var layer: RasterLayer = RasterLayer(displayItem: .rect(rect: rect, color: BrowserColor(cssName: "red")))
        layer.identity.ancestorChain = nodes.enumerated().map({ (ordinal: Int, node: UInt32) -> EffectScope in
            EffectScope(
                id: EffectScopeID(paint: 0, ordinal: ordinal),
                kind: .blend(opacity: 0.5, mode: nil),
                placement: EffectPlacement(rect: rect, node: Self.key(node), animatedTransform: false)
            )
        })
        return layer
    }

    private static func update(_ mode: BrowserBlendMode?, blur: Double, opacity: Double = 0.5) -> EffectUpdate {
        return EffectUpdate(
            style: PaintEffectStyle(opacity: opacity, blendMode: mode, translation: nil, blurRadius: blur),
            isAnimatedTransform: false
        )
    }
}
