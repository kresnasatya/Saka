import Foundation

struct RuleIndexState {
    var list: RuleList
    var media: MediaState
    var shadows: ShadowStyles
    var siblings: SiblingRules

    init() {
        self.list = RuleList()
        self.media = MediaState()
        self.shadows = ShadowStyles()
        self.siblings = SiblingRules([])
    }
}
