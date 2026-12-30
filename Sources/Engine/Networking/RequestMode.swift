// MARK: - RequestMode

// Fetch §2.2.5 "mode"
enum RequestMode: String, Sendable {
    case cors
    case noCORS = "no-cors"
    case sameOrigin = "same-origin"
    case navigate
}
