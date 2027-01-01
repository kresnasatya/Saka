import Foundation

// MARK: - RenderPass

enum RenderPass {
    static func run(_ given: consuming RenderInput) -> RenderResult {
        var input: RenderInput = given
        let facts: RenderFacts = input.facts
        let old: [StyleFields] = input.style.styles
        var marks: [StyleMarks] = taken(&input.style.marks)
        var result: StyleResult
        var effects: StyleEffects = StyleEffects()
        var ranStyle: Bool = false
        if let run: StyleRun = input.style.cascade {
            result = cascade(run, styles: old, marks: &marks, facts: facts, effects: &effects)
            ranStyle = true
        } else {
            result = StyleResult(styled: StyledNodes(nodeCount: old.count), applied: AppliedStyles(), marks: taken(&marks))
        }

        var tree: LayoutTree? = nil
        swap(&tree, &input.layout.tree)
        for id: NodeID in effects.changes.contentVisibility where tree != nil {
            LayoutInvalidation.childrenChanged(id, in: &tree!)
        }
        let layoutChanged: Bool = effects.changes.kinds.contains(.layout)
        var outcome: StyleOutcome = StyleOutcome(result: take(&result), effects: effects)
        guard facts.flags.contains(.treeDirty), let changes: LayoutDomChanges = input.layout.changes else {
            return RenderResult(style: outcome, layout: LayoutOutcome(tree: tree, effects: [], removed: [], progress: .idle))
        }
        if !layoutChanged, !facts.flags.contains(.viewportStyle), !facts.flags.contains(.forced),
            !facts.flags.contains(.geometryPending), let held: LayoutTree = tree, !held.documentNeedsLayout(counting: false)
        {
            return RenderResult(style: outcome, layout: LayoutOutcome(tree: tree, effects: [], removed: [], progress: .clean))
        }
        let run: LayoutRun = LayoutRun(
            changes: changes,
            old: old,
            ranStyle: ranStyle,
            place: LayoutPlace(root: input.layout.root, margin: input.layout.margin)
        )
        let laid: LayoutOutcome = layout(&outcome, tree: &tree, run: run, facts: facts)
        return RenderResult(style: outcome, layout: laid)
    }

    // MARK: - Style

    private static func cascade(
        _ run: StyleRun,
        styles: [StyleFields],
        marks: inout [StyleMarks],
        facts: RenderFacts,
        effects: inout StyleEffects
    ) -> StyleResult {
        let measure: MeasureTime? = facts.trace.measure
        measure?.start("BrowserTab.style")
        if facts.flags.contains(.onLane) { profiler.reset() }
        var made: StyleResult = profiler.measure("style.apply", {
            applyStyle(StyleInput(snapshot: run.snapshot, styles: styles, marks: taken(&marks), cascade: run.cascade))
        })
        effects = StyleEffects(&made, snapshot: run.snapshot, watches: run.watches)
        profiler.count("style.applied", by: effects.applied.count)
        measure?.stop("BrowserTab.style")
        emitStyleCounters(into: measure)
        profiler.emitProfile(into: measure, named: "profile.style", frame: facts.trace.frame)
        return made
    }

    private static func taken(_ marks: inout [StyleMarks]) -> [StyleMarks] {
        var taken: [StyleMarks] = []
        swap(&taken, &marks)
        return taken
    }

    private static func emitStyleCounters(into measure: MeasureTime?) {
        for (name, metric) in profiler.snapshot() where name.hasPrefix("style.") {
            guard metric.nanos > 0 || metric.count > 0 else { continue }
            measure?.counter(name, ["us": Int(metric.nanos / 1_000), "count": metric.count])
        }
    }

    // MARK: - Layout

    private struct LayoutRun {
        let changes: LayoutDomChanges
        let old: [StyleFields]
        let ranStyle: Bool
        let place: LayoutPlace
    }

    private struct LayoutPlace {
        let root: NodeID
        let margin: Size
    }

    private static func layout(
        _ style: inout StyleOutcome,
        tree held: inout LayoutTree?,
        run: LayoutRun,
        facts: RenderFacts
    ) -> LayoutOutcome {
        let measure: MeasureTime? = facts.trace.measure
        let span: String = facts.flags.contains(.onLane) ? "layout.async.document" : "BrowserTab.layout"
        measure?.start(span)
        profiler.reset()
        let inputs: LayoutInputs = profiler.measure("layout.inputs.build", {
            makeInputs(&style.result, previous: held?.inputs, run: run, facts: facts)
        })
        var progress: LayoutOutcome.Progress = .laidOut
        var tree: LayoutTree
        if held != nil {
            tree = takeTree(&held)
        } else {
            tree = LayoutTree(root: run.place.root, inputs: inputs)
            tree[document: tree.rootID].page.margin = run.place.margin
            progress = .built
        }
        tree.refreshInputs(inputs)
        if facts.flags.contains(.geometryPending) { tree.markDocumentGeometryDirty() }
        profiler.measure("layout.document", {
            tree.layoutDocument(viewport: facts.viewport, zoom: 1.0)
        })
        let layoutEffects: [LayoutEffect] = profiler.measure("layout.effects", { tree.takeEffects() })
        var removed: Set<LayoutID> = []
        if tree.needsSweep {
            removed = profiler.measure("layout.sweep", { tree.sweepUnreachable() })
        } else {
            profiler.count("layout.sweep.skipped")
        }
        measure?.stop(span)
        profiler.emitProfile(into: measure, named: "profile.layout", frame: facts.trace.frame)
        return LayoutOutcome(tree: tree, effects: layoutEffects, removed: removed, progress: progress)
    }

    private static func takeTree(_ held: inout LayoutTree?) -> LayoutTree {
        guard let tree: LayoutTree = held else { preconditionFailure("no layout tree to take") }
        held = nil
        return tree
    }

    private static func makeInputs(
        _ result: inout StyleResult,
        previous: LayoutInputs?,
        run: LayoutRun,
        facts: RenderFacts
    ) -> LayoutInputs {
        let fresh: LayoutInputsKey = run.changes.key
        let pending: Bool = !(previous?.styleChanges.isEmpty ?? true)
        let keyChanged: Bool = previous?.key.map({ key in
            key.document != fresh.document || key.domRevision != fresh.domRevision
                || key.imageRevision != fresh.imageRevision || key.styleEpoch != fresh.styleEpoch
        }) ?? true
        let blocked: Bool = pending && !facts.flags.contains(.onLane)
        let reusable: Bool = !run.ranStyle && !facts.flags.contains(.viewportStyle) && !blocked && !keyChanged && previous != nil
        facts.trace.measure?.counter(
            "layout.inputs.decision",
            [
                "reused": reusable ? 1 : 0,
                "stylesDirty": run.ranStyle ? 1 : 0,
                "viewportStyle": facts.flags.contains(.viewportStyle) ? 1 : 0,
                "pendingChanges": pending ? 1 : 0,
                "keyChanged": keyChanged ? 1 : 0,
            ]
        )
        if reusable, let previous {
            profiler.count("layout.inputs.reused", by: previous.nodes.count)
            return previous
        }
        let applied: AppliedStyles = result.applied
        let change: UInt64 = result.epochChange
        var columns: StyleColumns = StyleColumns(result: take(&result), styles: run.old)
        var inputs: LayoutInputs = LayoutInputsBuilder.apply(run.changes, previous: previous, styles: &columns)
        result = columns.result(applied: applied)
        inputs.key = LayoutInputsKey(
            document: fresh.document,
            domRevision: fresh.domRevision,
            imageRevision: fresh.imageRevision,
            styleEpoch: fresh.styleEpoch &+ change
        )
        return inputs
    }

    private static func take(_ result: inout StyleResult) -> StyleResult {
        var taken: StyleResult = StyleResult.empty
        swap(&taken, &result)
        return taken
    }
}
