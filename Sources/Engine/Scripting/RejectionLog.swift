import Foundation

// MARK: - RejectionLog

enum RejectionLog {
    static let isEnabled: Bool = ProcessInfo.processInfo.environment["SAKA_REJECTION_LOG"] == "1"
}
