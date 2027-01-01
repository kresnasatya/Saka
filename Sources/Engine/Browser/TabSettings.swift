// MARK: - TabSettings

// What a page asks the browser: the window it is in and how it is to be laid out.
struct TabSettings: Sendable, Equatable {
    var window: WindowSettings
    var layout: LayoutSettings
    var isActive: Bool
    var accessibilityIsOn: Bool

    var isVisible: Bool { window.isVisible && isActive }
    var hasFocus: Bool { window.hasFocus && isActive }
}

// MARK: - WindowSettings

struct WindowSettings: Sendable, Equatable {
    var display: DisplayInfo
    var isVisible: Bool
    var hasFocus: Bool
}

// MARK: - LayoutSettings

struct LayoutSettings: Sendable, Equatable {
    var usesAsyncLayout: Bool
    var forcesFullLayout: Bool
    var drawsBesideScripts: Bool
}
