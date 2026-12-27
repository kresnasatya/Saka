import Foundation

struct MediaFeatures: Equatable {
    let preferences: ColorPreferences
    let viewport: Size
    let resolution: CGFloat

    func value(of axis: MediaCondition.Axis) -> CGFloat {
        switch axis {
        case .width: return viewport.width
        case .height: return viewport.height
        case .resolution: return resolution
        }
    }

    func matches(_ query: MediaQuery?) -> Bool {
        return query?.matches(self) ?? true
    }
}
