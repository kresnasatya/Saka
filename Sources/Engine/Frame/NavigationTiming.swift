import Foundation

// MARK: - NavigationKind

// Navigation Timing §3.3.1
enum NavigationKind: String, Sendable {
    case navigate
    case reload
    case backForward = "back_forward"
}

// MARK: - NavigationTiming

struct NavigationTiming: Sendable {
    let kind: NavigationKind
    let address: WebURL
    let resource: ResourceTiming
    let lastModified: Date?
}

extension NavigationTiming: ScriptResult {
    var scriptValue: ScriptValue {
        guard case .object(var values) = resource.scriptValue else { return .undefined }
        values["name"] = .string(address.toString())
        values["type"] = .string(kind.rawValue)
        return .object(values)
    }
}
