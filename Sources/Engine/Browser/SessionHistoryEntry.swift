import Foundation

// MARK: - SessionHistoryEntry

// HTML §7.4.1.1 "session history entry"
struct SessionHistoryEntry {
    let id: Int
    let document: Int
    let initiator: RequestInitiator
    var url: WebURL
    var payload: String? = nil
    var state: String? = nil
    var scrollRestoration: ScrollRestoration = .auto
    var scroll: CGFloat? = nil
}

// MARK: - ScrollRestoration

// HTML §7.4.1.1 "scroll restoration mode"
enum ScrollRestoration: String {
    case auto
    case manual
}
