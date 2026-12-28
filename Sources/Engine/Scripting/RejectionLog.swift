import Foundation

// MARK: - RejectionLog

enum RejectionLog {
    @TaskLocal static var isEnabled: Bool = ProcessInfo.processInfo.environment["SAKA_REJECTION_LOG"] == "1"
}
