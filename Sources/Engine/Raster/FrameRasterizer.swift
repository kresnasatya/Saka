import Foundation

// MARK: - FrameRasterizer

struct FrameRasterizer: Sendable {
    let input: RasterInput
    let source: RenderedSource
    let trace: TraceContext
    let queuedAt: UInt64

    func plan(in store: TileStore) -> RasterPlan {
        let planStart: UInt64 = trace.measure?.timestamp() ?? queuedAt
        trace.measure?.interval(
            "raster.queueWait",
            MeasureTime.SpanInterval(start: queuedAt, end: planStart, category: .raster, frame: trace.frame)
        )
        trace.measure?.start("raster.plan", category: .raster, frame: trace.frame)

        trace.measure?.start("raster.composite", category: .raster, frame: trace.frame)
        var layers: [RasterLayer] =
            input.settings.flags.needsComposite
            ? RasterCompositor.compute(input, measure: trace.measure, frame: trace.frame)
            : input.scene.previousLayers
        trace.measure?.stop("raster.composite")

        let scale: ContentScale = input.settings.viewport.scale
        let tabHeight: CGFloat = input.settings.viewport.windowSize.height
        let prefetch: CGFloat = 2 * RasterLayer.tileSize
        let viewportHeight: CGFloat = tabHeight / scale.page
        let viewportWidth: CGFloat = input.settings.viewport.windowSize.width
        let region: RasterRegion = RasterRegion(
            hint: Rect(
                left: 0,
                top: input.scrollState.scroll - prefetch,
                right: viewportWidth,
                bottom: input.scrollState.scroll + viewportHeight + prefetch
            ),
            visible: Rect(
                left: 0,
                top: input.scrollState.scroll,
                right: viewportWidth,
                bottom: input.scrollState.scroll + viewportHeight
            )
        )

        let effectStrategies: [LayerEffectStrategy] = layers.map {
            LayerEffectStrategy.resolve($0, updates: input.scene.compositedUpdates)
        }
        let usesSublayers: Bool = !effectStrategies.contains {
            $0.kind == .blendFallback || $0.kind == .scrollFallback
        }

        trace.measure?.start("raster.plan.tiles", category: .raster, frame: trace.frame)
        var strips: [TileStrip] = []
        var deferred: Bool = false
        if usesSublayers {
            store.beginComposite(
                viewportTop: input.scrollState.scroll,
                viewportBottom: input.scrollState.scroll + viewportHeight
            )
            var budget: RasterBudget = RasterBudget(RasterLayer.rasterCapPerComposite)

            for index in layers.indices where effectStrategies[index].kind == .flat {
                strips.append(contentsOf: layers[index].rasterIfNeeded(
                    index: index,
                    grid: TileGrid(scale: scale),
                    store: store,
                    region: region,
                    budget: &budget
                ))
                layers[index].pruneTiles(
                    keepTop: input.scrollState.scroll - 4 * RasterLayer.tileSize,
                    keepBottom: input.scrollState.scroll + viewportHeight + 4 * RasterLayer.tileSize
                )
            }

            deferred = budget.remaining == 0
        }

        trace.measure?.stop("raster.plan.tiles")
        trace.measure?.stop("raster.plan")

        return RasterPlan(
            composition: RasterComposition(
                inputs: input,
                layers: layers,
                effectStrategies: effectStrategies,
                usesSublayers: usesSublayers,
            ),
            batch: TileBatch(
                strips: strips,
                tabHeight: tabHeight,
                deferred: deferred
            )
        )
    }

    func install(_ plan: RasterPlan, _ images: [(any BrowserImage)?], in store: TileStore) -> RasterOutput {
        var layers: [RasterLayer] = plan.composition.layers
        let effectStrategies: [LayerEffectStrategy] = plan.composition.effectStrategies

        trace.measure?.start("raster.install", category: .raster, frame: trace.frame)
        if plan.composition.usesSublayers {
            trace.measure?.start("raster.install.tiles", category: .raster, frame: trace.frame)
            for (i, strip) in plan.batch.strips.enumerated() {
                guard let stripImage = images[i] else { continue }
                for key in strip.tiles {
                    guard let tile = stripImage.cropped(
                        to: TileStrip.sliceRect(
                            for: key,
                            in: strip.bounds,
                            grid: TileGrid(scale: input.settings.viewport.scale)
                        )
                    ) else { continue }
                    layers[strip.layerIndex].tiles[key.index] = tile
                    store.insert(tile, key: key)
                }
            }
            trace.measure?.stop("raster.install.tiles")
            trace.measure?.counter("tiles", [
                "scroll": Int(input.scrollState.scroll),
                "hits": store.hits,
                "misses": store.misses,
                "missNew": store.missNew,
                "missStale": store.missStale,
                "missEvicted": store.missEvicted,
                "entries": store.entryCount,
                "pixels": store.retainedPixels,
                "layers": layers.count,
                "flat": effectStrategies.filter({ $0.kind == .flat }).count
            ], frame: trace.frame)
            if plan.batch.deferred {
                store.markDeferred()
            }
            trace.measure?.start("raster.effect", category: .raster, frame: trace.frame)
            for index in layers.indices where effectStrategies[index].kind == .window {
                RasterEffectCache.update(
                    &layers[index],
                    target: input.settings.viewport.target(
                        scale: input.settings.viewport.scale.effective
                    ),
                    blur: effectStrategies[index].blur
                )
            }
            trace.measure?.stop("raster.effect")
        }

        let drawList: [DisplayOp] = RasterDrawList.compute(layers: layers, inputs: input)
        let regionTop: CGFloat = input.scrollState.scroll
        var contentImage: (any BrowserImage)? = nil

        if !plan.composition.usesSublayers && input.settings.flags.needsDraw {
            let regionHeight: CGFloat = plan.batch.tabHeight
            trace.measure?.start("raster.bitmap")
            contentImage = input.settings.flags.needsDraw
                ? BitmapRenderer.render(
                    size: Size(
                        width: input.settings.viewport.windowSize.width,
                        height: regionHeight
                    ),
                    target: input.settings.viewport.target(
                        scale: input.settings.viewport.scale.display
                    ),
                    backgroundColor: input.settings.colors.canvas
                ) { r in
                    r.saveState()
                    ContentTransform(
                        pageZoom: input.settings.viewport.scale.page,
                        scroll: regionTop
                    ).apply(to: r)
                    renderDisplayList(drawList, renderer: r)
                    r.restoreState()
                }
                : nil
            trace.measure?.stop("raster.bitmap")
        }
        trace.measure?.stop("raster.install")

        return RasterOutput(
            compositedLayers: layers,
            drawList: drawList,
            content: RenderedContent(
                placements: plan.composition.usesSublayers ? RasterDrawList.placements(layers, effectStrategies: effectStrategies) : [],
                image: contentImage,
                usesSublayers: plan.composition.usesSublayers,
                source: source
            ),
            needsMoreTiles: store.needsMoreTiles
        )
    }
}
