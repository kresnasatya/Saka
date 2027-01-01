// MARK: - TabSettings

// What a page asks the browser: the window it is in, how it is to be laid out, and where to hand its work.
struct TabSettings: Sendable, Equatable {
    var window: WindowSettings
    var layout: LayoutSettings
    var activity: TabActivity
    let environment: TabEnvironment

    var isActive: Bool { activity.isActive }
    var accessibilityIsOn: Bool { activity.accessibilityIsOn }
    var isVisible: Bool { window.isVisible && activity.isActive }
    var hasFocus: Bool { window.hasFocus && activity.isActive }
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
