// MARK: - CanvasStatus

struct CanvasStatus {
    var revision: UInt64 = 0
    // HTML §4.12.5.6 "origin-clean"
    var isOriginClean: Bool = true
}
