import Foundation

struct MediaFeatures {
    let preferences: ColorPreferences
    let viewport: Size

    func matches(_ query: MediaQuery?) -> Bool {
        return query?.matches(self) ?? true
    }
}
