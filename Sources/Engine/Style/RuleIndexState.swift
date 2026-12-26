import Foundation

struct RuleIndexState {
    var list: RuleList
    var media: MediaState
    var shadows: ShadowStyles

    init() {
        self.list = RuleList()
        self.media = MediaState()
        self.shadows = ShadowStyles()
    }
}
