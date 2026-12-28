import CoreImage
import Testing

@testable import Engine
@testable import Saka

@Suite struct BlendModeFilterTests {
    @Test(arguments: BrowserBlendMode.allCases)
    func windowHasAFilterForExactlyTheModesTheEngineLeavesToIt(mode: BrowserBlendMode) {
        let filter: CIFilter? = mode.compositingFilterName.flatMap({ CIFilter(name: $0) })
        #expect((filter != nil) == mode.blendsInWindow)
    }
}
