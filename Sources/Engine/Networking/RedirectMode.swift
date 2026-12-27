// MARK: - RedirectMode

// Fetch §2.2.5 "redirect mode"
enum RedirectMode: String, Sendable {
    case follow
    case error
    case manual
}
