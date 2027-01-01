import Foundation

// MARK: - Settings from the window

extension TabContent {
    func change(to new: TabSettings?) {
        let old: TabSettings? = settings
        settings = new
        if old?.hasFocus == true, new?.hasFocus != true { pressedByKey = nil }
        if let new, old?.window.display != new.window.display, new.isActive { displayChanged() }
        if (old?.isVisible == true) != (new?.isVisible == true) { visibilityChanged() }
    }
}
