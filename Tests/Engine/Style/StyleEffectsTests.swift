import Testing

@testable import Engine
@testable import TestSupport

@Suite(.serialized)
@MainActor
struct StyleEffectsTests {
    private static let css: String = """
        .a { opacity: 1; color: red; display: block; transition: opacity 1s; }
        .b { opacity: 0.5; color: blue; display: none; transition: opacity 1s; }
        .img { background-image: url(x.png); }
        .k { animation: fade 1s; }
        """

    private func style(_ page: DOMBuilder) -> StyleResult {
        let rules: [RuleIndex.Rule] = CSSParser(Self.css).parse().rules
        let cascade: StyleCascade = StyleCascade(
            rules: TreeRules(document: RuleIndex(rules: CascadeOrder.sorted(rules)), userAgent: RuleIndex(rules: []), shadows: [:]),
            media: MediaFeatures(
                preferences: ColorPreferences(prefersDark: false, usesForcedColors: false),
                viewport: Size(width: 800, height: 600),
                resolution: 1
            ),
            scope: nil
        )
        return applyStyle(page.dom.styleInput(snapshot: StyleSnapshotBuilder.build(dom: page.dom), cascade: cascade))
    }

    private func restyled(_ page: DOMBuilder, _ box: NodeID, class name: String) -> StyleResult {
        page.dom.setAttributes(["class": name], of: box)
        StyleInvalidation.markNodeAndAncestors(page.dom.ref(box))
        return style(page)
    }

    @Test func aStartingTransitionPutsItsStartValueIntoTheResult() throws {
        let page: DOMBuilder = DOMBuilder()
        let box: NodeID = page.element("div", ["class": "a"], in: page.dom.root)
        page.dom.install(style(page))

        var result: StyleResult = restyled(page, box, class: "b")
        let snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: page.dom)
        let effects: StyleEffects = StyleEffects(&result, snapshot: snapshot, watches: StyleWatches(keyframes: nil, links: false))

        let start: TransitionStart = try #require(effects.animations.transitions.first)
        #expect(effects.animations.transitions.count == 1)
        #expect(start.node == box && start.animation.property == .opacity)
        let slot: Int = try #require(result.styled.slot(of: box.index))
        #expect(result.styled.fields[slot].computed.visual.effects.opacity == 1)
        #expect(page.dom.animations(of: box).isEmpty)
        #expect(page.dom[style: box].computed.visual.effects.opacity == 1)

        page.dom.install(result)
        #expect(page.dom[style: box].computed.visual.effects.opacity == 1)
        #expect(page.dom[style: box].computed.text.color == BrowserColor(cssName: "blue"))
    }

    @Test func effectsSayWhatChangedWithoutAskingThePage() {
        let page: DOMBuilder = DOMBuilder()
        let box: NodeID = page.element("div", ["class": "a"], in: page.dom.root)
        page.dom.install(style(page))

        var result: StyleResult = restyled(page, box, class: "b")
        let snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: page.dom)
        let effects: StyleEffects = StyleEffects(&result, snapshot: snapshot, watches: StyleWatches(keyframes: nil, links: false))

        #expect(effects.changes.kinds.contains(.paint))
        #expect(effects.changes.kinds.contains(.layout))
        #expect(effects.changes.kinds.contains(.structure))
        #expect(effects.applied == result.applied.nodes)
        #expect(effects.changes.fontSizes.isEmpty)
    }

    @Test func effectsListBackgroundsAndLinksOfTheAppliedNodes() {
        let page: DOMBuilder = DOMBuilder()
        let image: NodeID = page.element("div", ["class": "img"], in: page.dom.root)
        let link: NodeID = page.element("a", ["href": "/next"], in: page.dom.root)
        page.element("a", in: page.dom.root)
        var result: StyleResult = style(page)
        let snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: page.dom)

        let watching: StyleEffects = StyleEffects(&result, snapshot: snapshot, watches: StyleWatches(keyframes: nil, links: true))
        #expect(watching.resources.backgrounds.map(\.node) == [image])
        #expect(watching.resources.links.map(\.node) == [link])
        #expect(watching.resources.links.first?.href == "/next")

        let ignoring: StyleEffects = StyleEffects(&result, snapshot: snapshot, watches: StyleWatches(keyframes: nil, links: false))
        #expect(ignoring.resources.links.isEmpty)
    }

    private static let keyframes: [String: [Keyframe]] = CSSParser("@keyframes fade { from { opacity: 0.3; } to { opacity: 0.9; } }").parse().keyframes

    @Test func aKeyframeAnimationPutsItsStartValueIntoTheResult() throws {
        let page: DOMBuilder = DOMBuilder()
        let box: NodeID = page.element("div", ["class": "k"], in: page.dom.root)
        var result: StyleResult = style(page)
        let snapshot: StyleSnapshot = StyleSnapshotBuilder.build(dom: page.dom)
        let context: KeyframeContext = KeyframeContext(sheets: KeyframeSheets(document: Self.keyframes), running: AnimationTable())

        let effects: StyleEffects = StyleEffects(&result, snapshot: snapshot, watches: StyleWatches(keyframes: context, links: false))

        let start: KeyframeStart = try #require(effects.animations.keyframes.first)
        #expect(start.node == box && start.key == .keyframes("fade", .opacity))
        #expect(result.computed(at: box.index).visual.effects.opacity == 0.3)
        #expect(effects.changes.kinds.contains(.paint))
        #expect(page.dom[style: box].computed.visual.effects.opacity == 1)
    }

    @Test func aRunningKeyframeAnimationIsNotStartedAgain() {
        let page: DOMBuilder = DOMBuilder()
        let box: NodeID = page.element("div", ["class": "k"], in: page.dom.root)
        var running: AnimationTable = AnimationTable()
        let animation: StyleAnimation? = StyleAnimation.make(frames: Self.keyframes["fade"] ?? [], pace: AnimationPace(timing: FrameTiming(totalFrames: 60, easing: .ease))).first
        _ = running.add(animation!, key: .keyframes("fade", .opacity), to: box)
        var result: StyleResult = style(page)
        let context: KeyframeContext = KeyframeContext(sheets: KeyframeSheets(document: Self.keyframes), running: running)

        let effects: StyleEffects = StyleEffects(
            &result,
            snapshot: StyleSnapshotBuilder.build(dom: page.dom),
            watches: StyleWatches(keyframes: context, links: false)
        )

        #expect(effects.animations.keyframes.isEmpty)
    }
}
