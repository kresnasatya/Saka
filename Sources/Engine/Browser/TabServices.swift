// MARK: - TabServices

public struct TabServices: Sendable {
    public typealias Alert = @Sendable (_ title: String, _ message: String) -> Void
    public typealias Confirmation = @Sendable (_ title: String, _ message: String) -> Bool
    public typealias HostCheck = @Sendable (_ host: String) async -> Bool

    public static let standard: TabServices = TabServices(
        showAlert: { (title: String, message: String) -> Void in print("[alert] \(title): \(message)") },
        showConfirm: { (title: String, message: String) -> Bool in
            print("[confirm] \(title): \(message)")
            return true
        },
        pageSource: nil,
        hostExists: { (host: String) async -> Bool in await HostLookup.exists(host) }
    )

    public var showAlert: Alert
    public var showConfirm: Confirmation
    public var pageSource: PageSource?
    public var hostExists: HostCheck
}
