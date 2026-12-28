import Foundation
import Testing

@testable import Engine

@Suite
struct ContentPresentationStateTests {

    @Test func firstFrameBindsAtViewSize() {
        var state = ContentPresentationState()
        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 100, height: 50)
        )

        #expect(decision == .bind)
        #expect(state.baseViewSize == Size(width: 100, height: 50))
    }

    @Test func sizeChangePreviewsFromBaseViewSize() {
        var state = ContentPresentationState()
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 100, height: 50)
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 1, sequence: 2),
            viewSize: Size(width: 120, height: 50)
        )

        #expect(decision == .preview(from: Size(width: 100, height: 50)))
        #expect(state.baseViewSize == Size(width: 100, height: 50))
    }

    @Test func repeatedPreviewsUseTheBaseViewSize() {
        var state = ContentPresentationState()
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 100, height: 50)
        )
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 2),
            viewSize: Size(width: 120, height: 50)
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 1, sequence: 3),
            viewSize: Size(width: 140, height: 50)
        )

        #expect(decision == .preview(from: Size(width: 100, height: 50)))
        #expect(state.baseViewSize == Size(width: 100, height: 50))
    }

    @Test func sameSizeAfterPreviewStillPreviews() {
        var state = ContentPresentationState()
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 100, height: 50)
        )
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 2),
            viewSize: Size(width: 120, height: 50)
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 1, sequence: 3),
            viewSize: Size(width: 120, height: 50)
        )

        #expect(decision == .preview(from: Size(width: 100, height: 50)))
    }

    @Test func sameSizeAtBaseBinds() {
        var state = ContentPresentationState()
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 100, height: 50)
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 1, sequence: 2),
            viewSize: Size(width: 100, height: 50)
        )

        #expect(decision == .bind)
    }

    @Test func newContentRevisionBindsAtCurrentSize() {
        var state = ContentPresentationState()
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 100, height: 50)
        )
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 2),
            viewSize: Size(width: 120, height: 50)
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 3),
            viewSize: Size(width: 120, height: 50)
        )

        #expect(decision == .bind)
        #expect(state.baseViewSize == Size(width: 120, height: 50))
    }

    @Test func newRevisionPreviewsUntilLayoutMatchesViewport() {
        var state = ContentPresentationState()
        let first: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 100, height: 50),
            layoutSize: Size(width: 100, height: 50),
            stagingLayers: false
        )
        #expect(first == .bind)

        let whileResizing: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 2),
            viewSize: Size(width: 120, height: 50),
            layoutSize: Size(width: 100, height: 50),
            stagingLayers: false
        )
        #expect(whileResizing == .preview(from: Size(width: 100, height: 50)))

        let finished: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 3),
            viewSize: Size(width: 120, height: 50),
            layoutSize: Size(width: 120, height: 50),
            stagingLayers: false
        )
        #expect(finished == .bind)
    }

    @Test func staleLayoutPreviewsFromShownWidth() {
        var state = ContentPresentationState()
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 1440, height: 703),
            layoutSize: Size(width: 1440, height: 703),
            stagingLayers: false
        )
        state.didShow(
            layoutSize: Size(width: 1440, height: 703),
            viewSize: Size(width: 1440, height: 703),
            page: 1
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 2),
            viewSize: Size(width: 1201, height: 703),
            layoutSize: Size(width: 1220, height: 703),
            stagingLayers: false
        )

        #expect(decision == .preview(from: Size(width: 1440, height: 703)))
    }

    @Test func bindNotYetShownKeepsPreviewingFromShownWidth() {
        var state = ContentPresentationState()
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 1440, height: 703),
            layoutSize: Size(width: 1440, height: 703),
            stagingLayers: false
        )
        state.didShow(
            layoutSize: Size(width: 1440, height: 703),
            viewSize: Size(width: 1440, height: 703),
            page: 1
        )
        let staged: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 2),
            viewSize: Size(width: 1300, height: 703),
            layoutSize: Size(width: 1300, height: 703),
            stagingLayers: true
        )
        #expect(staged == .preview(from: Size(width: 1440, height: 703)))

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 3, sequence: 3),
            viewSize: Size(width: 1250, height: 703),
            layoutSize: Size(width: 1300, height: 703),
            stagingLayers: true
        )

        #expect(decision == .preview(from: Size(width: 1440, height: 703)))
    }

    @Test func fittingFrameBindsWhenNoLayersAreStaging() {
        var state = ContentPresentationState()
        state.didShow(
            layoutSize: Size(width: 1440, height: 703),
            viewSize: Size(width: 1440, height: 703),
            page: 1
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 2),
            viewSize: Size(width: 1300, height: 703),
            layoutSize: Size(width: 1300, height: 703),
            stagingLayers: false
        )

        #expect(decision == .bind)
    }

    @Test func stagingAtTheShownWidthBinds() {
        var state = ContentPresentationState()
        state.didShow(
            layoutSize: Size(width: 1300, height: 703),
            viewSize: Size(width: 1300, height: 703),
            page: 1
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 2),
            viewSize: Size(width: 1300, height: 703),
            layoutSize: Size(width: 1300, height: 703),
            stagingLayers: true
        )

        #expect(decision == .bind)
    }

    @Test func sameWidthDifferentHeightBinds() {
        var state = ContentPresentationState()
        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 900, height: 766),
            layoutSize: Size(width: 900, height: 700),
            stagingLayers: false
        )
        #expect(decision == .bind)
    }

    @Test func widthChangeIgnoresToolbarHeightDifference() {
        var state = ContentPresentationState()
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 900, height: 766),
            layoutSize: Size(width: 900, height: 700),
            stagingLayers: false
        )
        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 2),
            viewSize: Size(width: 500, height: 766),
            layoutSize: Size(width: 900, height: 700),
            stagingLayers: false
        )
        #expect(decision == .preview(from: Size(width: 900, height: 766)))
    }

    @Test func newContentRevisionAtNewSizeBindsThere() {
        var state = ContentPresentationState()
        _ = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 100, height: 50)
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 2),
            viewSize: Size(width: 160, height: 80)
        )

        #expect(decision == .bind)
        #expect(state.baseViewSize == Size(width: 160, height: 80))
    }

    // MARK: - Zoom rounding

    @Test func zoomedLayoutThatFillsTheViewBinds() {
        let zoom: CGFloat = 1.1 * 1.1
        let layoutWidth: CGFloat = 425 / zoom * zoom
        #expect(layoutWidth != 425)
        var state = ContentPresentationState()

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 425, height: 705),
            layoutSize: Size(width: layoutWidth, height: 705),
            stagingLayers: false
        )

        #expect(decision == .bind)
    }

    @Test func stagingBehindZoomedLayersBinds() {
        let zoom: CGFloat = 1.1 * 1.1
        var state = ContentPresentationState()
        state.didShow(
            layoutSize: Size(width: 425 / zoom * zoom, height: 705),
            viewSize: Size(width: 425, height: 705),
            page: zoom
        )

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 2, sequence: 2),
            viewSize: Size(width: 425, height: 705),
            layoutSize: Size(width: 425, height: 705),
            stagingLayers: true
        )

        #expect(decision == .bind)
    }

    @Test func onePointNarrowerLayoutStillPreviews() {
        var state = ContentPresentationState()

        let decision: ContentPresentationState.Decision = state.decide(
            revision: PresentedRevision(content: 1, sequence: 1),
            viewSize: Size(width: 425, height: 705),
            layoutSize: Size(width: 424, height: 705),
            stagingLayers: false
        )

        #expect(decision == .preview(from: Size(width: 424, height: 705)))
    }

    // MARK: - Zoom while older layers are on screen

    @Test(arguments: [(shown: 1.0, frame: 1.1), (shown: 1.1, frame: 1.1 * 1.1), (shown: 1.1, frame: 1.0)])
    func olderTilesStayOnDevicePixelsUntilTheNewZoomIsBound(zoom: (shown: CGFloat, frame: CGFloat)) {
        var state = ContentPresentationState()
        state.didShow(
            layoutSize: Size(width: 1440, height: 703),
            viewSize: Size(width: 1440, height: 703),
            page: zoom.shown
        )

        let page: CGFloat = state.layerPage(framePage: zoom.frame, showsOlderLayers: true)
        let shownTile: CGFloat = TileGrid(scale: ContentScale(display: 2, page: zoom.shown)).size
        let tilePixels: CGFloat = shownTile * page * 2

        #expect(abs(tilePixels - tilePixels.rounded()) < 1e-9)
    }

    @Test func boundLayersFollowTheFrameZoom() {
        var state = ContentPresentationState()
        state.didShow(
            layoutSize: Size(width: 1440, height: 703),
            viewSize: Size(width: 1440, height: 703),
            page: 1
        )

        #expect(state.layerPage(framePage: 1.1, showsOlderLayers: false) == 1.1)
    }

    @Test func firstFrameUsesItsOwnZoom() {
        let state = ContentPresentationState()

        #expect(state.layerPage(framePage: 1.1, showsOlderLayers: true) == 1.1)
    }

    // MARK: - Which generations are uploaded

    @Test func newerLayoutAtAnotherWidthIsStaged() {
        #expect(ContentPresentationState.stages(generation: 8, shown: 7))
    }

    @Test func generationOnScreenIsNotStagedAgain() {
        #expect(!ContentPresentationState.stages(generation: 7, shown: 7))
    }

    @Test func firstGenerationBindsInsteadOfStaging() {
        #expect(!ContentPresentationState.stages(generation: 1, shown: nil))
    }
}
